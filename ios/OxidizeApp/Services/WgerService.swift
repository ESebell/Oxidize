import Foundation

enum WgerService {
    // Wger muscle ID → English name mapping
    // Source: https://wger.de/api/v2/muscle/?format=json
    private static let muscleNames: [Int: String] = [
        1: "Biceps brachii",
        2: "Anterior deltoid",
        3: "Serratus anterior",
        4: "Pectoralis major",
        5: "Triceps brachii",
        6: "Rectus abdominis",
        7: "Gastrocnemius",
        8: "Gluteus maximus",
        9: "Trapezius",
        10: "Quadriceps femoris",
        11: "Biceps femoris",
        12: "Latissimus dorsi",
        13: "Brachialis",
        14: "Obliquus externus abdominis",
        15: "Soleus",
    ]

    static func muscleName(for id: Int) -> String {
        muscleNames[id] ?? "Unknown"
    }

    // Erector spinae overrides — Wger saknar denna muskel helt (inte i deras muskel-DB)
    // Namnvarianter från Wger-sökresultat inkluderade.
    private static let erectorSpinaeExercises: [String: (primary: [String], secondary: [String])] = [
        // Deadlifts (Wger: baseId 184 "Deadlifts")
        "deadlifts": (["Erector spinae", "Gluteus maximus"], ["Biceps femoris", "Quadriceps femoris"]),
        "deadlift": (["Erector spinae", "Gluteus maximus"], ["Biceps femoris", "Quadriceps femoris"]),
        // Romanian Deadlift (Wger: baseId 507, 1750, 1652, 1700)
        "romanian deadlift": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        "barbell romanian deadlift (rdl)": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        "dumbbell romanian deadlift": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        "dumbbell romanian deadlifts": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        "romanian deadlift, single leg": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        "single leg rdl": (["Erector spinae", "Biceps femoris"], ["Gluteus maximus"]),
        // Hyperextensions (Wger: baseId 301, 1809, 1348, 1143)
        "hyperextensions": (["Erector spinae"], ["Gluteus maximus", "Biceps femoris"]),
        "reverse hyperextension": (["Erector spinae"], ["Gluteus maximus", "Biceps femoris"]),
        "lower back extensions": (["Erector spinae"], []),
        "back extensión": (["Erector spinae"], ["Gluteus maximus"]),
    ]

    /// Supplement erector spinae for exercises where Wger lacks this muscle.
    /// Only replaces data for known erector spinae exercises; trusts Wger otherwise.
    static func supplementErectorSpinae(name: String, primary: [String], secondary: [String]) -> (primary: [String], secondary: [String]) {
        if let override = erectorSpinaeExercises[name.lowercased()] {
            return override
        }
        return (primary, secondary)
    }

    // Name-based fallback overrides — för övningar utan wgerId
    // Täcker: övningar som inte finns i Wger, svenska namn, och övningar
    // vars Wger-namn inte matchar exakt vid sökning
    private static let nameOverrides: [String: (primary: [String], secondary: [String])] = [
        // Övningar som inte finns i Wger
        "mountain climbers": (["Rectus abdominis"], ["Quadriceps femoris", "Anterior deltoid"]),
        "dead bug": (["Rectus abdominis"], ["Obliquus externus abdominis"]),
        "shoulder taps": (["Rectus abdominis"], ["Anterior deltoid", "Obliquus externus abdominis"]),
        // Övningar vars Wger-namn inte matchar vid sökning
        "facepulls": (["Trapezius"], ["Anterior deltoid"]),
        "face pulls": (["Trapezius"], ["Anterior deltoid"]),
        "hip thrusts": (["Gluteus maximus"], ["Biceps femoris"]),
        "hip thrust": (["Gluteus maximus"], ["Biceps femoris"]),
        "squats": (["Quadriceps femoris", "Gluteus maximus"], ["Biceps femoris"]),
        "lunges": (["Quadriceps femoris", "Gluteus maximus"], ["Biceps femoris"]),
        "seated cable row": (["Latissimus dorsi", "Trapezius"], ["Biceps brachii"]),
        "shoulder press": (["Anterior deltoid"], ["Triceps brachii"]),
        // Svenska övningsnamn
        "latsdrag": (["Latissimus dorsi"], ["Biceps brachii"]),
        "sidolyft": (["Anterior deltoid"], []),
        "sittande rodd": (["Latissimus dorsi", "Trapezius"], ["Biceps brachii"]),
        "sittande vadpress": (["Soleus"], ["Gastrocnemius"]),
        "stående vadpress": (["Gastrocnemius"], ["Soleus"]),
        "utfallssteg": (["Quadriceps femoris", "Gluteus maximus"], ["Biceps femoris"]),
    ]

    /// Apply name-based overrides — only used in fallback path (no wgerId available)
    static func applyOverrides(name: String, primary: [String], secondary: [String]) -> (primary: [String], secondary: [String]) {
        // Check erector spinae first
        if let override = erectorSpinaeExercises[name.lowercased()] {
            return override
        }
        // Then name overrides
        if let override = nameOverrides[name.lowercased()] {
            return override
        }
        return (primary, secondary)
    }

    // Wger has no Swedish names, so common Swedish search words are translated first.
    private static let swedishSearchTerms: [String: String] = [
        "marklyft": "deadlift",
        "knäböj": "squat",
        "bänkpress": "bench press",
        "axelpress": "shoulder press",
        "militärpress": "military press",
        "utfall": "lunge",
        "utfallssteg": "lunge",
        "rodd": "row",
        "latsdrag": "lat pulldown",
        "sidolyft": "lateral raise",
        "bicepscurl": "biceps curl",
        "hantelcurl": "dumbbell curl",
        "benpress": "leg press",
        "bencurl": "leg curl",
        "benspark": "leg extension",
        "vadpress": "calf raise",
        "tåhävning": "calf raise",
        "armhävning": "push up",
        "armhävningar": "push up",
        "plankan": "plank",
        "situps": "sit up",
        "höftlyft": "hip thrust",
        "ryggresning": "hyperextension",
        "chins": "chin up",
    ]

    static func englishSearchTerm(for query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return swedishSearchTerms[trimmed.lowercased()] ?? trimmed
    }

    /// Searches Wger's exerciseinfo endpoint (the old /exercise/search/ endpoint was removed).
    /// Muscles, equipment and image come back in the same response.
    private static func searchInfo(term: String, limit: Int) async throws -> [WgerExerciseInfoResult] {
        var components = URLComponents(string: "https://wger.de/api/v2/exerciseinfo/")!
        components.queryItems = [
            URLQueryItem(name: "name__search", value: term),
            URLQueryItem(name: "language__code", value: "en"),
            URLQueryItem(name: "limit", value: String(limit)),
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw OxidizeError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return try JSONDecoder().decode(WgerExerciseInfoPage.self, from: data).results
    }

    static func searchExercises(query: String) async throws -> [WgerExercise] {
        let term = englishSearchTerm(for: query)
        guard !term.isEmpty else { return [] }

        return try await searchInfo(term: term, limit: 20).compactMap { info in
            guard let name = info.englishName else { return nil }
            let (primary, secondary) = applyOverrides(
                name: name,
                primary: info.muscles.map { muscleName(for: $0.id) },
                secondary: info.musclesSecondary.map { muscleName(for: $0.id) }
            )
            return WgerExercise(
                id: info.id,
                baseId: info.id,
                name: name,
                primaryMuscles: primary,
                secondaryMuscles: secondary,
                imageUrl: info.images.first?.image,
                equipment: info.equipment.first?.name
            )
        }
    }

    /// Fetch muscle data from exerciseinfo endpoint using base_id
    static func fetchMuscles(baseId: Int) async -> (primary: [String], secondary: [String]) {
        do {
            let url = URL(string: "https://wger.de/api/v2/exerciseinfo/\(baseId)/?format=json")!
            let (data, _) = try await URLSession.shared.data(from: url)
            let info = try JSONDecoder().decode(WgerExerciseInfo.self, from: data)

            let primary = info.muscles.map { muscleName(for: $0.id) }
            let secondary = info.musclesSecondary.map { muscleName(for: $0.id) }
            return (primary, secondary)
        } catch {
            return ([], [])
        }
    }

    // Name aliases for exercises whose local name differs from Wger's name
    private static let nameAliases: [String: String] = [
        "hammercurls": "Hammer Curls",
        "squats": "Barbell Squat",
        "deadlift": "Deadlift, Barbell",
        "lunges": "Lunges",
        "leg curls": "Leg Curl",
        "seated cable row": "Seated Row",
    ]

    /// Search for an exercise by exact name and return its muscles + baseId.
    /// Only accepts exact name match (case-insensitive) — never falls back to partial matches.
    static func lookupByName(exerciseName: String) async -> (baseId: Int, primary: [String], secondary: [String])? {
        guard !exerciseName.isEmpty else { return nil }

        // Check name overrides first (exercises not in Wger, Swedish names, etc.)
        if let override = nameOverrides[exerciseName.lowercased()] {
            return (0, override.primary, override.secondary)
        }
        // Check erector spinae overrides (Wger lacks this muscle)
        if let override = erectorSpinaeExercises[exerciseName.lowercased()] {
            return (0, override.primary, override.secondary)
        }

        // Check alias first
        let searchName = nameAliases[exerciseName.lowercased()] ?? exerciseName

        do {
            // Exact name match only (case-insensitive)
            guard let match = try await searchInfo(term: searchName, limit: 20).first(where: {
                $0.englishName?.lowercased() == searchName.lowercased()
            }), let name = match.englishName else { return nil }

            let (primary, secondary) = applyOverrides(
                name: name,
                primary: match.muscles.map { muscleName(for: $0.id) },
                secondary: match.musclesSecondary.map { muscleName(for: $0.id) }
            )
            return primary.isEmpty ? nil : (match.id, primary, secondary)
        } catch {
            return nil
        }
    }
}
