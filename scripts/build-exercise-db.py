#!/usr/bin/env python3
"""Bygger ios/OxidizeApp/Resources/exercises.json från free-exercise-db (Unlicense).

Källa: https://github.com/yuhonas/free-exercise-db  (dist/exercises.json)
Kör:   python3 scripts/build-exercise-db.py <sökväg till nedladdad exercises.json>
"""
import json
import sys
from pathlib import Path

# free-exercise-db-muskel -> appens muskelnamn (måste finnas i muskelkartan).
# Underarmar och adduktorer saknas i kartan och tas därför inte med.
MUSCLES = {
    "abdominals": "Rectus abdominis",
    "hamstrings": "Biceps femoris",
    "calves": "Gastrocnemius",
    "shoulders": "Anterior deltoid",
    "glutes": "Gluteus maximus",
    "abductors": "Gluteus maximus",
    "quadriceps": "Quadriceps femoris",
    "biceps": "Biceps brachii",
    "triceps": "Triceps brachii",
    "chest": "Pectoralis major",
    "lower back": "Erector spinae",
    "traps": "Trapezius",
    "middle back": "Trapezius",
    "neck": "Trapezius",
    "lats": "Latissimus dorsi",
}

# Styrketotalen (Big 4) matchar på exakt dessa namn, så grundövningarna behåller dem.
RENAMES = {
    "Barbell Deadlift": "Deadlift",
    "Barbell Squat": "Squats",
    "Barbell Bench Press - Medium Grip": "Bench Press",
    "Barbell Shoulder Press": "Shoulder Press",
}


def mapped(muscles, exclude=()):
    out = []
    for m in muscles:
        name = MUSCLES.get(m)
        if name and name not in out and name not in exclude:
            out.append(name)
    return out


def main():
    source = json.loads(Path(sys.argv[1]).read_text())
    names = {e["name"] for e in source}
    assert not (set(RENAMES.values()) & names), "namnkrock"

    result = []
    for e in source:
        if e["category"] == "stretching":
            continue
        primary = mapped(e["primaryMuscles"])
        entry = {
            "id": e["id"],
            "name": RENAMES.get(e["name"], e["name"]),
            "primary": primary,
            "secondary": mapped(e["secondaryMuscles"], exclude=primary),
        }
        if e.get("equipment"):
            entry["equipment"] = e["equipment"]
        if len(e["images"]) >= 2:
            entry["images"] = True
        result.append(entry)

    result.sort(key=lambda x: x["name"].lower())
    target = Path(__file__).resolve().parent.parent / "ios/OxidizeApp/Resources/exercises.json"
    target.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"{len(result)} övningar -> {target} ({target.stat().st_size // 1024} kB)")


if __name__ == "__main__":
    main()
