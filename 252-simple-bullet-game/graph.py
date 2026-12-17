from pathlib import Path
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from sklearn.metrics import roc_curve, precision_recall_curve

out = Path("results")
graphs = out / "graphs"
graphs.mkdir(parents=True, exist_ok=True)

s = pd.read_csv("data/sessions.csv")
t = pd.read_csv("data/telemetry.csv")
m = pd.read_csv(out / "metrics.csv")
scores = pd.read_csv(out / "scores.csv")
early = pd.read_csv(out / "early_warning.csv")

names = {
    0: "Normal",
    1: "Boss Reset",
    2: "Excess Bullets"
}

models = [
    "Deep SVDD",
    "Isolation Forest",
    "One-Class SVM"
]

s["condition"] = s.bug_type.map(names)

def save(name):
    plt.tight_layout()
    plt.savefig(graphs / (name + ".png"), dpi=300)
    plt.savefig(graphs / (name + ".pdf"))
    plt.close()

print("Sessions:", len(s))
print("Telemetry observations:", len(t))
print("Missing values:", s.isna().sum().sum() + t.isna().sum().sum())
print("Duplicate telemetry rows:", t.duplicated().sum())
print("Manifested defects:", (s.bug_onset >= 0).sum())
print("Zero-second sessions:", (s.duration == 0).sum())
print("\nAgent and bug distribution:")
print(pd.crosstab(s.agent_type, s.condition))
print("\nGameplay outcomes:")
print(pd.crosstab(s.condition, s.outcome))
print("\nAverage session duration:")
print(s.groupby("condition").duration.mean())

stats = s.groupby("condition").agg(
    sessions=("session_id", "count"),
    mean_duration=("duration", "mean"),
    win_rate=("outcome", lambda x: (x == "win").mean()),
    manifested=("bug_onset", lambda x: (x >= 0).sum())
)

stats.to_csv(out / "dataset_stats.csv")
s.condition.value_counts().plot.bar(figsize=(7, 4))
plt.title("Dataset Distribution")
plt.ylabel("Number of Sessions")
plt.xticks(rotation=0)
save("dataset_distribution")
pd.crosstab(
    s.condition, s.outcome
).plot.bar(figsize=(8, 5))
plt.title("Gameplay Outcomes by Condition")
plt.ylabel("Number of Sessions")
plt.xlabel("Condition")
plt.xticks(rotation=0)
save("gameplay_outcomes")
s.boxplot(
    column="duration",
    by="condition",
    figsize=(8, 5)
)
plt.suptitle("")
plt.title("Session Duration by Condition")
plt.xlabel("Condition")
plt.ylabel("Duration (seconds)")
save("session_duration")
main = m[m.subset == "all"].set_index("model").loc[models]

main[[
    "roc_auc", "average_precision",
    "precision", "recall", "f1"
]].plot.bar(figsize=(10, 5))

plt.title("Anomaly Detection Performance")
plt.ylabel("Score")
plt.xlabel("Algorithm")
plt.ylim(0, 1.05)
plt.xticks(rotation=0)
save("model_comparison")
plt.figure(figsize=(7, 5))

for model in models:
    fpr, tpr, _ = roc_curve(scores.label, scores[model])
    auc = main.loc[model, "roc_auc"]
    plt.plot(fpr, tpr, label=f"{model} ({auc:.3f})")
plt.plot([0, 1], [0, 1], "--", label="Random")
plt.xlabel("False Positive Rate")
plt.ylabel("True Positive Rate")
plt.title("ROC Curves")
plt.legend()
save("roc_curves")
plt.figure(figsize=(7, 5))
for model in models:
    precision, recall, _ = precision_recall_curve(
        scores.label, scores[model]
    )
    ap = main.loc[model, "average_precision"]
    plt.plot(recall, precision, label=f"{model} ({ap:.3f})")
plt.xlabel("Recall")
plt.ylabel("Precision")
plt.title("Precision-Recall Curves")
plt.legend()
save("precision_recall_curves")
main[["reset_recall", "bullet_recall"]].rename(
    columns={
        "reset_recall": "Boss Reset",
        "bullet_recall": "Excess Bullets"
    }
).plot.bar(figsize=(8, 5))
plt.title("Detection Recall by Bug Type")
plt.ylabel("Recall")
plt.xlabel("Algorithm")
plt.ylim(0, 1.05)
plt.xticks(rotation=0)
save("bug_recall")

for model in models:
    plt.figure(figsize=(7, 5))
    for label, name in [(0, "Normal"), (1, "Defective")]:
        plt.hist(
            scores.loc[scores.label == label, model],
            bins=40,
            alpha=.6,
            density=True,
            label=name
        )
    plt.axvline(
        main.loc[model, "threshold"],
        linestyle="--",
        label="Threshold"
    )
    plt.title(model + " Anomaly Scores")
    plt.xlabel("Anomaly Score")
    plt.ylabel("Density")
    plt.legend()
    save(model.lower().replace(" ", "_").replace("-", "_") + "_scores")
m.pivot(
    index="model",
    columns="subset",
    values="roc_auc"
).loc[models].rename(
    columns={
        "all": "All Sessions",
        "nonzero": "Nonzero Duration"
    }
).plot.bar(figsize=(8, 5))
plt.title("ROC-AUC Without Zero-Second Sessions")
plt.ylabel("ROC-AUC")
plt.ylim(0, 1.05)
plt.xticks(rotation=0)
save("nonzero_comparison")
defects = early[early.label == 1].copy()
defects["condition"] = defects.bug_type.map(names)

summary = defects.groupby("condition").agg(
    sessions=("session_id", "count"),
    detected=("first_post_onset_alert", "count"),
    before_end=("detected_before_end", "sum"),
    pre_onset_alerts=("pre_onset_alert", "sum"),
    median_delay=("detection_delay", "median")
)
summary["detection_rate"] = summary.detected / summary.sessions
summary["before_end_rate"] = summary.before_end / summary.sessions
summary["median_warning"] = defects[
    defects.detected_before_end
].groupby("condition").lead_to_end.median()
summary.to_csv(out / "early_warning_summary.csv")
summary[["detection_rate", "before_end_rate"]].rename(
    columns={
        "detection_rate": "Detected After Onset",
        "before_end_rate": "Detected Before End"
    }
).plot.bar(figsize=(8, 5))
plt.title("Early Detection Performance")
plt.ylabel("Proportion of Defective Sessions")
plt.ylim(0, 1.05)
plt.xticks(rotation=0)
save("early_detection")
summary[["median_delay", "median_warning"]].rename(
    columns={
        "median_delay": "Detection Delay",
        "median_warning": "Warning Time"
    }
).plot.bar(figsize=(8, 5))
plt.title("Detection Delay and Warning Time")
plt.ylabel("Seconds")
plt.xticks(rotation=0)
save("warning_time")
print("\nModel results:")
print(main.to_string())
print("\nEarly warning results:")
print(summary.to_string())
print("\nNormal session false alarm rate:", early[early.label == 0].first_alert.notna().mean())
print("\nGraphs saved to:", graphs)