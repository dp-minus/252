import argparse
from pathlib import Path
import numpy as np
import pandas as pd
import torch
from torch import nn
from sklearn.preprocessing import StandardScaler

p = argparse.ArgumentParser()
p.add_argument("--telemetry", default="data/telemetry.csv")
p.add_argument("--out", default="results")
a = p.parse_args()
out = Path(a.out)
s = pd.read_csv(out / "split.csv")
t = pd.read_csv(a.telemetry).sort_values(
    ["session_id", "timestamp"], kind="stable"
)
t = t.merge(s[["session_id", "split"]], on="session_id")
cols = [
    "player_x", "player_y", "player_hp",
    "player_vx", "player_vy", "is_shooting",
    "shots_fired", "damage_taken",
    "boss_x", "boss_y", "boss_hp", "boss_vx",
    "attack_state", "enemy_bullets",
    "player_bullets", "bullets_spawned"
]
train = t[t.split == "train"].sample(
    n=min(50000, (t.split == "train").sum()),
    random_state=42
)
scaler = StandardScaler().fit(train[cols])
torch.manual_seed(42)
torch.set_num_threads(2)
net = nn.Sequential(
    nn.Linear(len(cols), 32, bias=False),
    nn.LeakyReLU(.1),
    nn.Linear(32, 8, bias=False)
)
x = torch.tensor(scaler.transform(train[cols]).astype(np.float32))

with torch.no_grad():
    center = net(x).mean(0)
    center = torch.where(
        center.abs() < .1,
        torch.where(center < 0, -.1, .1),
        center
    )
opt = torch.optim.Adam(
    net.parameters(),
    lr=.001,
    weight_decay=1e-6
)

for epoch in range(20):
    for idx in torch.randperm(len(x)).split(256):
        loss = ((net(x[idx]) - center)**2).sum(1).mean()
        opt.zero_grad()
        loss.backward()
        opt.step()
    if (epoch + 1) % 5 == 0:
        print("Epoch:", epoch + 1, "/ 20")

t = t[t.split != "train"].copy()

z = torch.tensor(
    scaler.transform(t[cols]).astype(np.float32)
)

with torch.no_grad():
    t["score"] = torch.cat([
        ((net(batch) - center)**2).sum(1)
        for batch in z.split(8192)
    ]).numpy()

threshold = t[t.split == "validation"].groupby(
    "session_id"
).score.max().quantile(.95)
t = t[t.split == "test"].merge(
    s[[
        "session_id", "bug_type", "bug_onset",
        "duration", "label", "outcome"
    ]],
    on="session_id"
)
rows = []

for sid, g in t.groupby("session_id"):
    r = g.iloc[0]
    flags = g[g.score > threshold].timestamp
    post = flags[flags >= r.bug_onset] if r.label else flags.iloc[:0]
    first = flags.min() if len(flags) else np.nan
    after = post.min() if len(post) else np.nan
    rows.append(dict(
        session_id=sid,
        bug_type=r.bug_type,
        bug_onset=r.bug_onset,
        duration=r.duration,
        outcome=r.outcome,
        label=r.label,
        first_alert=first,
        first_post_onset_alert=after,
        pre_onset_alert=bool(
            r.label and (flags < r.bug_onset).any()
        ),
        detected_before_end=bool(
            r.label and len(post) and after < r.duration
        ),
        detection_delay=after - r.bug_onset if r.label else np.nan,
        lead_to_end=r.duration - after
    ))
r = pd.DataFrame(rows)
r.to_csv(out / "early_warning.csv", index=False)
print("Threshold:", threshold)
print("Normal false alarm rate:",
      r[r.label == 0].first_alert.notna().mean())

for typ, g in r[r.label == 1].groupby("bug_type"):
    print("\nBug type:", typ)
    print("Sessions:", len(g))
    print("Detected after onset:", g.first_post_onset_alert.notna().sum())
    print("Detected before end:", g.detected_before_end.sum())
    print("Pre-onset alerts:", g.pre_onset_alert.sum())
    print("Median detection delay:", g.detection_delay.median())
    print("Median warning time:",
          g.loc[g.detected_before_end, "lead_to_end"].median())