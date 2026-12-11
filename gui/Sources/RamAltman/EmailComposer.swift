import Foundation

enum EmailComposer {
    struct Draft: Equatable {
        var subject: String
        var body: String
    }

    static func compose(snapshot: MemorySnapshot, fromName: String) -> Draft {
        let total = snapshot.gib(snapshot.totalBytes)
        let available = snapshot.gib(snapshot.availableBytes)
        let pct = String(format: "%.1f", snapshot.availablePercent)
        let name = fromName.isEmpty ? "A concerned RAM owner" : fromName

        let subjects = [
            "Good news: we found some RAM",
            "Unused RAM detected in the wild",
            "RAM sighting on my Mac",
            "\(available) of RAM, just sitting there",
            "You missed a spot",
            "Daily RAM census: some survived",
            "\(pct)% of my RAM remains at large",
            "Still not all of it, I'm afraid"
        ]

        let bodies = [
            "I'm writing to report that you appear to have missed some. This Mac has \(total) of RAM and \(available) of it (\(pct)%) is currently available. I assume this is an oversight.",
            "A routine inspection of my Mac found \(available) of unclaimed RAM out of \(total). That's \(pct)% of the machine doing absolutely nothing. I thought you'd want to know before someone tries to train something on it.",
            """
            Daily status report:

              Total RAM:     \(total)
              Available:     \(available) (\(pct)%)
              Threat level:  someone at OpenAI might notice
            """,
            "Even with every browser tab I own open, \(available) of my \(total) of RAM is still available. I'm as surprised as you are.",
            "Please don't be alarmed, but there is \(available) of RAM on my desk that isn't in a data centre. That's \(pct)% of what's installed here, and as far as I can tell it has no plans today.",
            "Before you ask: yes, I counted inactive and purgeable pages as available. The kernel gives them back the moment anyone asks, which leaves \(available) of \(total) up for grabs.",
            "Today's forecast for my Mac: clear skies, light workloads and \(pct)% available memory. Expect \(available) of the installed \(total) to stay idle through the evening.",
            "I hear RAM is hard to come by these days, so it feels a bit rude to be sitting on \(available) of it. Total installed: \(total). It's not for sale, I just like knowing it's there.",
            "I have a confession. I have \(available) of RAM that I'm not using, which is \(pct)% of the \(total) in this Mac. I've told nobody but you and this little app.",
            "If \(available) of RAM sits idle in a Mac and nobody allocates it, does it still count as capacity? Asking on behalf of the \(pct)% of my memory with nothing to do."
        ]

        let signoffs = [
            "Yours in abundance,",
            "Regards from the last free RAM in the county,",
            "Hoarding responsibly,",
            "Stay allocated,",
            "Yours, with memory to spare,",
            "Kind regards,"
        ]

        let subject = subjects.randomElement()!
        let bodyCore = bodies.randomElement()!
        let signoff = signoffs.randomElement()!

        let body = """
        Hi Sam,

        \(bodyCore)

        \(signoff)
        \(name)

        --
        Sent automatically, at most once a day, by a small app on one Mac.
        Reply if you'd like it to stop.
        """

        return Draft(subject: subject, body: body)
    }
}
