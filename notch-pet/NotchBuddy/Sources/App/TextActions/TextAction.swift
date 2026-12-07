import Foundation

/// One of the right-click text actions. The Services menu entry names map to these.
enum TextAction: String, CaseIterable, Identifiable {
    case fixSpelling, improve, shorter, friendlier
    case draftReply, explainError, summarise, translate
    var id: String { rawValue }

    var title: String {
        switch self {
        case .fixSpelling: return "Fix spelling"
        case .improve:     return "Improve"
        case .shorter:     return "Make shorter"
        case .friendlier:  return "Make friendlier"
        case .draftReply:  return "Draft a reply"
        case .explainError: return "Explain this error"
        case .summarise:   return "Summarise"
        case .translate:   return "Translate"
        }
    }

    /// Target language for Translate (Settings; defaults to English).
    static var translateLanguage: String {
        let v = UserDefaults.standard.string(forKey: "translateLanguage") ?? ""
        return v.isEmpty ? "English" : v
    }

    /// What the model is told. Every prompt ends the same way: the text only, nothing else.
    var instruction: String {
        let tail = " Keep the language of the text. Keep line breaks, lists and formatting. Reply with the resulting text only: no preamble, no quotes, no explanation."
        switch self {
        case .fixSpelling: return "Fix spelling, grammar and punctuation in the text below. Change nothing else: keep the wording, tone and length." + tail
        case .improve:     return "Rewrite the text below so it reads clearly and well, with the same meaning and roughly the same length." + tail
        case .shorter:     return "Rewrite the text below at about half its length, keeping its meaning and tone." + tail
        case .friendlier:  return "Rewrite the text below in a warmer, friendlier voice, with the same meaning." + tail
        case .draftReply:  return "The text below is a message the user received. Draft the user's reply: short, warm and specific, answering every question in it, in the language of the message. Reply with the draft only: no preamble, no quotes, no explanation."
        case .explainError: return "The text below is an error message, a log or a stack trace. In at most five short lines: what it means, the most likely cause, and the first thing to try. Reply with those lines only."
        case .summarise:   return "Summarise the text below in three to five lines for someone who will not read it: the point, the key facts and numbers, and anything they must do. Keep the language of the text. Reply with the summary only."
        case .translate:   return "Translate the text below into \(Self.translateLanguage). Keep the tone, formatting and line breaks. Reply with the translation only."
        }
    }
}

/// The job shown in the island: what was selected, what came back.
struct TextActionJob: Equatable {
    enum Status: Equatable { case running, done, failed(String) }
    var action: TextAction
    var input: String
    var output: String = ""
    var status: Status = .running
    /// The app the text was selected in; Replace pastes back into it.
    var sourceBundleId: String? = nil
    var startedAt = Date()
}
