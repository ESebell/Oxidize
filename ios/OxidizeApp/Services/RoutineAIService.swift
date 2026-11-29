import Foundation
import Supabase

/// Generates routines through the `generate-routine` Edge Function.
/// The AI key and the system prompt live on the server, never in the app.
enum RoutineAIService {
    static func generateRoutine(
        passCount: Int,
        goal: String,
        description: String,
        targetAreas: String,
        style: String,
        equipment: String,
        duration: String,
        supersets: Bool,
        finishers: Bool,
        bodyweight: Double?
    ) async throws -> (name: String, focus: String, passes: [Pass]) {
        let bwStr = bodyweight.map { "Min kroppsvikt: \(formatWeight($0)) kg" } ?? ""
        let userPrompt = """
        Skapa en träningsrutin med dessa parametrar:
        - Antal pass: \(passCount)
        - Mål: \(goal)
        - Beskrivning: \(description)
        - Målområden: \(targetAreas)
        - Träningsstil: \(style)
        - Utrustning: \(equipment)
        - Passlängd: \(duration)
        - Supersets: \(supersets ? "Ja, gärna" : "Nej")
        - Finishers: \(finishers ? "Ja, 2-3 per pass" : "Nej")
        \(bwStr)
        """

        let responseText = try await requestRoutine(prompt: userPrompt)

        // Extract JSON from response (may be wrapped in ```json ... ```)
        let jsonString = extractJSON(from: responseText)
        guard let jsonData = jsonString.data(using: .utf8) else {
            throw OxidizeError.networkError("Ogiltigt svar från AI")
        }

        struct AIRoutine: Codable {
            var name: String
            var focus: String
            var passes: [Pass]
        }

        let routine = try JSONDecoder().decode(AIRoutine.self, from: jsonData)

        // Validate and clean superset integrity
        let cleanedPasses = routine.passes.map { pass -> Pass in
            var exercises = pass.exercises
            let finishers = pass.finishers

            // Remove broken supersets
            for i in exercises.indices {
                if exercises[i].isSuperset {
                    let partnerName = exercises[i].supersetWith ?? ""
                    let hasPartner = exercises.contains { $0.name == partnerName && $0.isSuperset }
                    if !hasPartner {
                        exercises[i].isSuperset = false
                        exercises[i].supersetWith = nil
                        exercises[i].supersetName = nil
                    }
                }
            }

            return Pass(name: pass.name, description: pass.description, exercises: exercises, finishers: finishers)
        }

        return (routine.name, routine.focus, cleanedPasses)
    }

    private struct RoutineRequest: Encodable { let prompt: String }
    private struct RoutineResponse: Decodable { let text: String }

    @MainActor
    private static func requestRoutine(prompt: String) async throws -> String {
        do {
            let response: RoutineResponse = try await SupabaseService.shared.client.functions.invoke(
                "generate-routine",
                options: FunctionInvokeOptions(body: RoutineRequest(prompt: prompt))
            )
            return response.text
        } catch let FunctionsError.httpError(code, data) {
            // Show the server's own explanation instead of a generic text.
            struct ServerError: Decodable { let error: String; let detail: String? }
            let server = try? JSONDecoder().decode(ServerError.self, from: data)
            let reason = [server?.error, server?.detail].compactMap { $0 }.joined(separator: " – ")
            print("[RoutineAI] HTTP \(code): \(reason)")
            throw OxidizeError.networkError(reason.isEmpty ? "AI-tjänsten svarade med fel \(code)" : "\(reason) (\(code))")
        } catch let error as URLError where error.code == .timedOut {
            throw OxidizeError.networkError("AI:n tog för lång tid på sig. Försök igen.")
        } catch {
            print("[RoutineAI] request failed: \(error)")
            throw OxidizeError.networkError("AI-tjänsten kunde inte nås: \(error.localizedDescription)")
        }
    }

    private static func extractJSON(from text: String) -> String {
        // Remove ```json ... ``` wrapping
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```json") {
            cleaned = String(cleaned.dropFirst(7))
        } else if cleaned.hasPrefix("```") {
            cleaned = String(cleaned.dropFirst(3))
        }
        if cleaned.hasSuffix("```") {
            cleaned = String(cleaned.dropLast(3))
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
