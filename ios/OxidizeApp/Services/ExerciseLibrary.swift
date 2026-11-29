import Foundation

/// One exercise from the bundled database (free-exercise-db, built by scripts/build-exercise-db.py).
struct LibraryExercise: Decodable, Identifiable, Hashable {
    var id: String
    var name: String
    var primary: [String]
    var secondary: [String]
    var equipment: String?
    var images: Bool?

    /// Start and end position photos, hosted in the free-exercise-db repository.
    var imageURLs: [URL] {
        guard images == true else { return [] }
        return (0...1).compactMap {
            URL(string: "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/\(id)/\($0).jpg")
        }
    }
}

/// Exercise search that works offline: the whole database ships inside the app.
enum ExerciseLibrary {
    static let all: [LibraryExercise] = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let exercises = try? JSONDecoder().decode([LibraryExercise].self, from: data)
        else {
            assertionFailure("exercises.json saknas eller är trasig")
            return []
        }
        return exercises
    }()

    private static let byName: [String: LibraryExercise] = {
        Dictionary(all.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
    }()

    /// Exact name match, ignoring case.
    static func find(name: String) -> LibraryExercise? {
        byName[name.trimmingCharacters(in: .whitespaces).lowercased()]
    }

    // The database only has English names. Swedish search words are translated,
    // longest first so that "marklyft" wins over "lyft".
    private static let swedishTerms: [(String, String)] = [
        ("raka marklyft", "stiff-legged deadlift"),
        ("rumänska marklyft", "romanian deadlift"),
        ("rumänsk marklyft", "romanian deadlift"),
        ("sittande rodd", "seated cable rows"),
        ("militärpress", "military press"),
        ("skivstång", "barbell"),
        ("armhävning", "pushup"),
        ("ryggresning", "hyperextension"),
        ("utfallssteg", "lunge"),
        ("tåhävning", "calf raise"),
        ("axelpress", "shoulder press"),
        ("bänkpress", "bench press"),
        ("bröstpress", "chest press"),
        ("kettlebell", "kettlebell"),
        ("marklyft", "deadlift"),
        ("latsdrag", "pulldown"),
        ("sidolyft", "lateral raise"),
        ("framåtlyft", "front raise"),
        ("benspark", "leg extension"),
        ("bencurl", "leg curl"),
        ("benpress", "leg press"),
        ("benlyft", "leg raise"),
        ("vadpress", "calf raise"),
        ("höftlyft", "hip thrust"),
        ("situps", "sit-up"),
        ("plankan", "plank"),
        ("liggande", "lying"),
        ("sittande", "seated"),
        ("stående", "standing"),
        ("lutande", "incline"),
        ("knäböj", "squat"),
        ("hantel", "dumbbell"),
        ("maskin", "machine"),
        ("kabel", "cable"),
        ("utfall", "lunge"),
        ("flyes", "flyes"),
        ("chins", "chin-up"),
        ("rodd", "row"),
        ("curl", "curl"),
        ("press", "press"),
        ("dips", "dips"),
        ("smal", "close-grip"),
        ("bred", "wide-grip"),
        ("lyft", "raise"),
    ]

    /// Lowercased search words in English, with Swedish words translated.
    static func searchWords(for query: String) -> [String] {
        var rest = query.lowercased()
        var words: [String] = []
        for (swedish, english) in swedishTerms where rest.contains(swedish) {
            rest = rest.replacingOccurrences(of: swedish, with: " ")
            words.append(contentsOf: english.split(separator: " ").map(String.init))
        }
        words.append(contentsOf: rest.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "-" }).map(String.init))
        return words
    }

    /// Every search word must occur in the name or the equipment. Best matches first.
    static func search(_ query: String, limit: Int = 50) -> [LibraryExercise] {
        let words = searchWords(for: query)
        guard !words.isEmpty else { return [] }
        let phrase = words.joined(separator: " ")

        func matches(_ haystack: String, _ word: String) -> Bool {
            if haystack.contains(word) { return true }
            // "deadlifts" should find "deadlift", and "pushup" should find "push-up"
            if word.hasSuffix("s"), word.count > 3, haystack.contains(String(word.dropLast())) { return true }
            return haystack.replacingOccurrences(of: "-", with: "").contains(word.replacingOccurrences(of: "-", with: ""))
        }

        func singular(_ text: String) -> String {
            text.hasSuffix("s") ? String(text.dropLast()) : text
        }

        let scored: [(LibraryExercise, Int)] = all.compactMap { exercise in
            let name = exercise.name.lowercased()
            let haystack = name + " " + (exercise.equipment ?? "")
            guard words.allSatisfy({ matches(haystack, $0) }) else { return nil }

            var score = name.count // shorter names are usually the basic variant
            if singular(name) == singular(phrase) { score -= 1000 }
            else if name.hasPrefix(phrase) { score -= 500 }
            else if name.contains(phrase) { score -= 250 }
            return (exercise, score)
        }

        return scored
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.name < $1.0.name }
            .prefix(limit)
            .map(\.0)
    }
}
