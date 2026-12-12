import DeskPet
import Foundation
import ManagerKit

/// The setup call, on the app's side. He rings when the app is first opened and at the
/// start of each day, asks how long you are working today and what to keep you off, and
/// you answer by picking from the list under the chat.
///
/// The questions, what you have picked and what he says next are all `DaySetup`
/// (ManagerKit, with the tests). This puts his lines in the call and, once you have
/// answered the last one, hands what you picked to `ManagerHost`, which is the only one
/// that saves anything. Hang up before that and nothing is changed.
@MainActor
final class SetupCall {
    private let call = ManagerCall.shared
    private var setup: DaySetup?
    private var done: (DaySetup.Outcome) -> Void = { _ in }
    /// Goes up when a setup call starts or stops, so a late answer to an old one does nothing.
    private var turn = 0

    var isOn: Bool { setup != nil }

    /// He rings to set up the day, starting from the banned sites as they are. `done` runs
    /// once, with what to save, if you answer every question. On a call that is already on
    /// (you called him and asked for it) he goes straight to the questions.
    func begin(sites: [String], firstTime: Bool, needsAccess: Bool, done: @escaping (DaySetup.Outcome) -> Void) {
        let made = DaySetup(sites: sites, now: Date(), firstTime: firstTime, needsAccess: needsAccess)
        setup = made
        self.done = done
        turn += 1
        out("manager setup: ringing")
        call.ring(about: Lines.setupTopic) { [weak self] in
            guard let self, self.setup != nil else { return }
            self.call.asking = true
            self.say(made.opening())
        }
    }

    /// The call is over, or something else needs him. Nothing is saved.
    func stop() {
        guard setup != nil else { return }
        out("manager setup: stopped, nothing saved")
        setup = nil
        turn += 1
    }

    /// You picked one of the answers under the chat. False if this was not for the setup call.
    func picked(_ place: Int) -> Bool {
        guard var now = setup else { return false }
        let next = now.choose(place)
        setup = now
        say(next)
        return true
    }

    private func say(_ turn: DaySetup.Turn) {
        for (place, line) in turn.lines.enumerated() {
            let last = place == turn.lines.count - 1
            call.say(line, replies: last ? BubbleButton.picks(turn.choices) : [])
        }
        guard let outcome = turn.outcome else { return }
        out("manager setup: done")
        setup = nil
        self.turn += 1
        done(outcome)
    }
}
