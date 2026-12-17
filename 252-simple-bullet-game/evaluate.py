import argparse
from pathlib import Path
import numpy as np
import pandas as pd
import torch
from torch import nn
from sklearn.preprocessing import StandardScaler
from sklearn.ensemble import IsolationForest
from sklearn.svm import OneClassSVM
from sklearn.metrics import roc_auc_score, average_precision_score, precision_score, recall_score, f1_score
from sklearn.model_selection import GroupShuffleSplit

p = argparse.ArgumentParser()
p.add_argument("--sessions", default="data/sessions.csv")
p.add_argument("--telemetry", default="data/telemetry.csv")
p.add_argument("--out", default="results")
a = p.parse_args()
out = Path(a.out)
out.mkdir(parents=True, exist_ok=True)
s = pd.read_csv(a.sessions)
t = pd.read_csv(a.telemetry).sort_values(["session_id", "timestamp"], kind="stable")
#Exclude sessions where the configured bug did not occur
s = s[(s.bug_type == 0) | (s.bug_onset >= 0)].copy()
s["label"] = (s.bug_onset >= 0).astype(int)
#Keep consecutive sessions together to avoid data leakage
s["block"] = (s.session_id - 1) // 10
split = GroupShuffleSplit(n_splits=1, test_size=.25, random_state=42)
tr, te = next(split.split(s, groups=s.block))
rest, test = s.iloc[tr], s.iloc[te]
tr, va = next(GroupShuffleSplit(
    n_splits=1, test_size=1/3, random_state=43
).split(rest, groups=rest.block))
train, val = rest.iloc[tr], rest.iloc[va]
train = train[train.label == 0]
val = val[val.label == 0]
cols = [
    "player_x", "player_y", "player_hp",
    "player_vx", "player_vy", "is_shooting",
    "shots_fired", "damage_taken",
    "boss_x", "boss_y", "boss_hp", "boss_vx",
    "attack_state", "enemy_bullets",
    "player_bullets", "bullets_spawned"
]
#Convert sessions into a numerical feature vector
g = t.groupby("session_id")[cols]
x = g.agg(["first", "last", "mean", "std", "min", "max"]).fillna(0)
x.columns = ["_".join(c) for c in x.columns]
x.to_csv(out / "features.csv")
scaler = StandardScaler().fit(x.loc[train.session_id])
def arr(ids):
    return scaler.transform(x.loc[ids]).astype(np.float32)
X = arr(train.session_id)
V = arr(val.session_id)
T = arr(test.session_id)
y = test.label.to_numpy()
print("Features:", X.shape[1])
print("Training:", len(X))
print("Validation:", len(V))
print("Testing:", len(T))
print("Test labels:", test.label.value_counts().to_dict())
#Deep SVDD
torch.manual_seed(42)
torch.set_num_threads(2)
net = nn.Sequential(
    nn.Linear(X.shape[1], 64, bias=False),
    nn.LeakyReLU(.1),
    nn.Linear(64, 16, bias=False)
)
xt = torch.tensor(X)
with torch.no_grad():
    center = net(xt).mean(0)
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
for epoch in range(40):
    for idx in torch.randperm(len(xt)).split(128):
        loss = ((net(xt[idx]) - center)**2).sum(1).mean()
        opt.zero_grad()
        loss.backward()
        opt.step()
    if (epoch + 1) % 10 == 0:
        print("Deep SVDD epoch:", epoch + 1, "/ 40")
def deep(z):
    with torch.no_grad():
        return ((net(torch.tensor(z)) - center)**2).sum(1).numpy()
models = {"Deep SVDD": deep}
#Baseline algorithms
for name, model in [
    ("Isolation Forest", IsolationForest(
        n_estimators=100,
        random_state=42,
        n_jobs=2
    )),
    ("One-Class SVM", OneClassSVM(
        nu=.05,
        gamma="scale"
    ))
]:
    print("Training:", name)
    model.fit(X)
    models[name] = lambda z, m=model: -m.score_samples(z)
#Evaluation
rows = []
scores = test[[
    "session_id", "agent_type", "bug_type",
    "bug_onset", "duration", "label"
]].copy()
for name, score in models.items():
    threshold = np.quantile(score(V), .95)
    z = score(T)
    pred = z > threshold
    scores[name] = z
    scores[name + " flag"] = pred.astype(int)
    for subset, mask in [
        ("all", np.ones(len(y), bool)),
        ("nonzero", test.duration.to_numpy() > 0)
    ]:
        yy = y[mask]
        pp = pred[mask]
        zz = z[mask]
        bugs = test.bug_type.to_numpy()[mask]
        rows.append(dict(
            model=name,
            subset=subset,
            roc_auc=roc_auc_score(yy, zz),
            average_precision=average_precision_score(yy, zz),
            precision=precision_score(yy, pp, zero_division=0),
            recall=recall_score(yy, pp),
            f1=f1_score(yy, pp),
            fpr=pp[yy == 0].mean(),
            reset_recall=pp[bugs == 1].mean(),
            bullet_recall=pp[bugs == 2].mean(),
            threshold=threshold
        ))
metrics = pd.DataFrame(rows)
metrics.to_csv(out / "metrics.csv", index=False)
scores.to_csv(out / "scores.csv", index=False)
pd.concat([
    train.assign(split="train"),
    val.assign(split="validation"),
    test.assign(split="test")
]).to_csv(out / "split.csv", index=False)
print(metrics.to_string(index=False))