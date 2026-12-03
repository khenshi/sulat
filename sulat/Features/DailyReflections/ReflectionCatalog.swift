import Foundation

enum ReflectionCatalog {
    static let publicPreviews = [
        "A quiet moment is here when you want it.", "There is room for a few words.", "Your journal is here whenever it suits you.",
        "You can pause and notice your day.", "Make a little space for reflection.", "A thought can be worth keeping.", "Open Sulat when you would like to reflect."
    ]
    static let messages: [ReflectionMessage] = {
        let texts: [[String]] = [
            ["What intention would feel useful today?", "What would you like to notice this morning?", "What is one thing you can give your attention to?", "How would you like to begin at your own pace?", "What might make a little room in your day?", "What would you like to carry with you today?", "What is worth making time for this morning?", "What would a kind beginning look like for you?"],
            ["What do you notice about your day so far?", "What would help you pause for a moment?", "What needs your attention this afternoon?", "Is there anything you would like to approach differently?", "What is one small thing you can choose next?", "What has caught your interest today?", "What would you like to make space for now?", "What can wait while you take a breath?"],
            ["What would you like to remember from today?", "What can you leave on the page tonight?", "Which moment deserves a little attention?", "What felt different from what you expected?", "What would you like to set down for now?", "What did you notice about yourself today?", "What might you want to return to tomorrow?", "How would you describe this day in your own words?"],
            ["What is a small next step that feels possible?", "What matters to you about what you are doing?", "Where would you like to put your energy?", "What would beginning again look like today?", "What can you try without needing certainty?", "Which part of your plans still feels meaningful?", "What would make your next step more manageable?", "What can you choose at your own pace?"],
            ["A page can hold a thought without solving it.", "A quiet observation can be a beginning.", "The ordinary can be worth remembering.", "A small moment can have room on the page.", "A story can be written a little at a time.", "Noticing is one way to meet a day.", "An unfinished thought can still belong here.", "A pause can give a thought some space."],
            ["I can begin with what I notice.", "My words do not need to be polished.", "I can take this page at my own pace.", "I can leave space for uncertainty.", "I can choose what I share with this journal.", "I can write a little and stop when I want.", "I can return to a thought when I am ready.", "I can make room for more than one feeling."],
            ["What would you like to remember about this week?", "Which moments are you still thinking about?", "What did this week make room for?", "What would you like to carry into next week?", "What surprised you over the past few days?", "Which questions would you like to revisit?", "What might you want more or less space for?", "How would you describe this week without judging it?"],
            ["Is there a moment you would like to mark?", "What makes a moment worth keeping for you?", "What would you like to remember about a change?", "Which details would help you revisit an important day?", "What did a meaningful moment bring to mind?", "What would you like to say to your future self?", "Is there a turning point you want to describe?", "What feels worth acknowledging in your own words?"],
            ["What would you like to put on the page?", "Is there a thought you would like to keep?", "What is here for you to notice right now?", "Would a few words help you remember this moment?", "What would you like to give a little space to?", "Where would you like to begin today?", "What could you write without needing an answer?", "What would you like your journal to hold?" ]
        ]
        func make(_ category: ReflectionCategory, index: Int, text: String, condition: ReflectionCondition = .general) -> ReflectionMessage {
            let number = ReflectionCategory.allCases.firstIndex(of: category)! * 100 + index
            let id = UUID(uuidString: String(format: "96D82A6A-0DC8-493D-902A-%012d", number))!
            let question = category == .quotation || category == .affirmation ? text + "\n\nWhat does this thought bring up for you?" : text
            return ReflectionMessage(id: id, category: category, text: text, question: question, condition: condition)
        }
        var result = ReflectionCategory.allCases.enumerated().flatMap { offset, category in
            texts[offset].enumerated().map { make(category, index: $0.offset, text: $0.element) }
        }
        let extras: [(ReflectionCategory, ReflectionCondition, String)] = [
            (.morning, .gentle, "What would a gentler start make room for today?"),
            (.morning, .appreciation, "Is there something you would like to appreciate as you begin?"),
            (.afternoon, .rest, "What would you like to notice about taking a pause?"),
            (.evening, .calm, "What would you like to remember about a quieter moment?"),
            (.evening, .gentle, "What can you offer yourself as this day closes?"),
            (.motivation, .connection, "What would you like to reflect on about connection?"),
            (.affirmation, .gentle, "I can meet this moment without having every answer."),
            (.weekly, .weekly, "Is there a moment from your recent journal you would like to revisit?"),
            (.milestone, .milestone, "What would you like to remember about the moment you marked?"),
            (.reminder, .appreciation, "Is there a moment you would like to savor on the page?")
        ]
        for (index, extra) in extras.enumerated() { result.append(make(extra.0, index: 50 + index, text: extra.2, condition: extra.1)) }
        return result
    }()
    static func general(_ category: ReflectionCategory) -> ReflectionMessage { messages.first { $0.category == category && !$0.personalized }! }
}
