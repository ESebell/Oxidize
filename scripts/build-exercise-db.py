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


GLUTES, HAMS, QUADS = "Gluteus maximus", "Biceps femoris", "Quadriceps femoris"
ERECTORS, LATS, TRAPS = "Erector spinae", "Latissimus dorsi", "Trapezius"
ABS, OBLIQUES = "Rectus abdominis", "Obliquus externus abdominis"
CALVES, SOLEUS = "Gastrocnemius", "Soleus"

OBLIQUE_WORDS = ("twist", "oblique", "side bend", "side bridge", "wood chop", "woodchop",
                 "windmill", "air bike", "bicycl", "side plank", "russian")


def refine(name, source, primary, secondary):
    """Rättar det som källdatan förenklar. Den anger bara EN huvudmuskel per övning,
    vilket undervärderar rumpa och baksida lår i veckovolymen för flerledsövningar."""
    n = name.lower()

    # Rodd: källans "middle back" räknas på latsen, med kappmuskeln som bimuskel.
    if source["primaryMuscles"] == ["middle back"]:
        primary, secondary = [LATS], [TRAPS] + [m for m in secondary if m not in (LATS, TRAPS)]

    # Vader anges som bimuskel för nästan alla benövningar; behåll bara riktiga vadövningar.
    if CALVES not in primary:
        secondary = [m for m in secondary if m != CALVES]

    if "deadlift" in n:
        if "romanian" in n or "stiff" in n:
            primary = [HAMS, GLUTES]
            secondary = [ERECTORS] + [m for m in secondary if m not in (HAMS, GLUTES, ERECTORS)]
        elif primary in ([ERECTORS], [HAMS], [GLUTES], [QUADS]):
            primary = [ERECTORS, GLUTES]
            secondary = [HAMS, QUADS] + [m for m in secondary if m not in (ERECTORS, GLUTES, HAMS, QUADS)]
    elif ("squat" in n or "lunge" in n) and primary == [QUADS]:
        primary = [QUADS, GLUTES]
        secondary = [m for m in secondary if m != GLUTES]
    elif "hip thrust" in n or "glute bridge" in n or "hip raise" in n:
        primary = [GLUTES]
        secondary = [HAMS] + [m for m in secondary if m not in (GLUTES, HAMS)]

    if primary == [ABS] and any(w in n for w in OBLIQUE_WORDS):
        primary = [OBLIQUES, ABS]

    if "hammer curl" in n and "Brachialis" not in secondary:
        secondary = ["Brachialis"] + secondary

    if "seated" in n and "calf" in n and primary == [CALVES]:
        primary, secondary = [SOLEUS], [CALVES]

    return primary, secondary


def main():
    source = json.loads(Path(sys.argv[1]).read_text())
    names = {e["name"] for e in source}
    assert not (set(RENAMES.values()) & names), "namnkrock"

    result = []
    for e in source:
        if e["category"] == "stretching":
            continue
        name = RENAMES.get(e["name"], e["name"])
        primary = mapped(e["primaryMuscles"])
        secondary = mapped(e["secondaryMuscles"], exclude=primary)
        primary, secondary = refine(name, e, primary, secondary)
        entry = {"id": e["id"], "name": name, "primary": primary, "secondary": secondary}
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
