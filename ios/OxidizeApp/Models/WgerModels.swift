import Foundation

struct WgerExercise: Codable, Identifiable, Hashable {
    var id: Int
    var baseId: Int
    var name: String
    var primaryMuscles: [String]
    var secondaryMuscles: [String]
    var imageUrl: String?
    var equipment: String?
}

// Response from /api/v2/exerciseinfo/?name__search=...
struct WgerExerciseInfoPage: Decodable {
    var results: [WgerExerciseInfoResult]
}

struct WgerExerciseInfoResult: Decodable {
    struct Translation: Decodable {
        var name: String
        var language: Int
    }
    struct Image: Decodable {
        var image: String
    }

    var id: Int
    var translations: [Translation]
    var muscles: [WgerMuscle]
    var musclesSecondary: [WgerMuscle]
    var equipment: [WgerEquipment]
    var images: [Image]

    enum CodingKeys: String, CodingKey {
        case id, translations, muscles, equipment, images
        case musclesSecondary = "muscles_secondary"
    }

    /// Wger language id 2 is English.
    var englishName: String? {
        translations.first { $0.language == 2 }?.name
    }
}

struct WgerMuscle: Codable {
    var id: Int
    var name: String
    var nameEn: String?

    enum CodingKeys: String, CodingKey {
        case id, name
        case nameEn = "name_en"
    }
}

struct WgerEquipment: Codable {
    var name: String
}

// Response from /api/v2/exerciseinfo/{base_id}/
struct WgerExerciseInfo: Codable {
    var muscles: [WgerMuscle]
    var musclesSecondary: [WgerMuscle]

    enum CodingKeys: String, CodingKey {
        case muscles
        case musclesSecondary = "muscles_secondary"
    }
}
