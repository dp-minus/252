# Deep SVDD for Automated Game Playtesting: Early Detection of Software Defects Through Anomaly Detection

A simple bullet hell game made in Godot 4 to evaluate anomaly detection using algorithms Deep SVDD, Isolation Forest, and One-Class SVM.

## Running the Game

1. Import the project into Godot 4.
2. Open the main game scene (should open by default).
3. Configure the experiment settings via configurable variables in the Game node's Inspector. You can also modify the max sessions variable in the Game Script.
4. Run the project.

To generate gameplay data faster, run the following from the project directory:

```bash
godot --headless --path . --fixed-fps 60 --disable-render-loop
```
If godot is not part of path, copy path to godot.exe
Example:
```
& "path to godot.exe"  --headless --path . --fixed-fps 60 --disable-render-loop
```

## Dataset

`telemetry.csv` is not included due to GitHub's file size limit. To regenerate the dataset, move/delete `sessions.csv` from the `data` folder, set Max Sessions to 10000 in the Game Inspector, and run the game.

Both CSV files will be generated in the `data` folder.

## Running the ML Experiments

Install the following libraries:

```bash
pip install numpy pandas scikit-learn torch matplotlib
```

Run these scripts in order from the project directory:

```bash
python evaluate.py
python early_warning.py
python graph.py
```

The experiment results, evaluation metrics, and graphs will be saved in the `results` folder.
