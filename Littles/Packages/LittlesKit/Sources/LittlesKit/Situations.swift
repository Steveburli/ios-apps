import Foundation

/// "Where are we" on the Play tab.
public enum PlaySpot: String, Codable, CaseIterable, Identifiable {
    case home, walk, playground, park, car

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .home: return "Home"
        case .walk: return "Walking"
        case .playground: return "Playground"
        case .park: return "Park"
        case .car: return "Car"
        }
    }

    public var emoji: String {
        switch self {
        case .home: return "🏠"
        case .walk: return "🚶"
        case .playground: return "🛝"
        case .park: return "🌳"
        case .car: return "🚗"
        }
    }

    /// Where an idea from the first library fits, from its inside/outside tag.
    public static func defaults(for place: Place) -> [PlaySpot] {
        switch place {
        case .inside: return [.home]
        case .outside: return [.park, .walk]
        case .either: return [.home, .park]
        }
    }
}

/// "Play style": you play with them, or they play on their own while you're close.
public enum PlayStyle: String, Codable, CaseIterable, Identifiable {
    case together, solo

    public var id: String { rawValue }
    public var title: String { self == .together ? "Together" : "On their own" }
}

/// How much prep an idea needs.
public enum PlaySetup: String, Codable, CaseIterable, Identifiable {
    /// Nothing to get out: play right now, anywhere.
    case ready
    /// A few things from around the house.
    case few
    /// Make something first (cut, tape, build).
    case diy

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ready: return "No setup"
        case .few: return "A few things"
        case .diy: return "DIY setup"
        }
    }
}

/// How to change a game for one age band, so both boys play the same thing.
public struct AgeTweak: Hashable {
    public var minMonths: Int
    public var maxMonths: Int
    public var text: String

    public init(_ ages: ClosedRange<Int>, _ text: String) {
        minMonths = ages.lowerBound
        maxMonths = ages.upperBound
        self.text = text
    }

    /// Under 3.
    public static func little(_ text: String) -> AgeTweak { AgeTweak(0...35, text) }
    /// 3 and up.
    public static func big(_ text: String) -> AgeTweak { AgeTweak(36...120, text) }
}

extension ActivityLibrary {
    /// Places and play styles for ideas from the first library, where the
    /// inside/outside default isn't the whole story.
    static func retag(_ activity: Activity) -> Activity {
        var activity = activity
        switch activity.id {
        case "playground": activity.spots = [.playground]
        case "puddle-jump", "nature-walk", "bike-ride": activity.spots = [.walk, .park]
        case "bubbles-baby": activity.spots = [.home, .park, .playground]
        case "chalk-art": activity.spots = [.home, .park]
        case "sing-actions", "narrate": activity.spots = [.home, .walk, .park, .car]
        case "color-hunt": activity.spots = [.home, .walk, .park]
        case "library": activity.spots = []
        default: break
        }
        switch activity.id {
        case "sensory-bottles", "tissue-pull", "muffin-tin", "sticky-wall", "tape-road", "playdough", "fort", "pouring", "board-books":
            activity.styles = [.together, .solo]
        default: break
        }
        return activity
    }
}

/// Researched ideas for a situation: where you are, who's there, and whether
/// you're playing or they are. Batch 1, December 2026, for Steve to review
/// and trim (see `Littles/PLAY-IDEAS.md`). General ideas written for this app,
/// not copied; `source` names where the idea or the safety point comes from.
public enum SituationIdeas {
    public static let batch1: [Activity] = [
        // Home (DIY and no setup)
        Activity("s-noodle-course", "Pool noodle obstacle course", "🌀", ages: 15...72, minutes: 20, place: .either, energy: .active,
                 skills: [.movement, .thinking],
                 materials: ["3–4 pool noodles", "A serrated bread knife (grown-up only)", "Painter's tape", "2 chairs, or 2 yard stakes outside"],
                 steps: ["Grown-up cuts one noodle in half for two short hurdles, and leaves the others whole.",
                         "Hurdles: tape a half-noodle across the legs of two chairs, a hand or two off the floor. Outside, push each end onto a yard stake.",
                         "Tunnel: bend a whole noodle into an arch and tape both ends to the floor (or push them into the grass).",
                         "Balance line: lay a whole noodle flat to walk along.",
                         "Run the course in order: jump, crawl, balance, back to the start."],
                 why: "Jumping, crawling and balancing in one loop works big muscles and following a sequence, and it packs away in a closet.",
                 spots: [.home, .park], styles: [.together, .solo], setup: .diy,
                 safety: "Only a grown-up cuts the noodles. Vacuum up foam crumbs, which little ones like to chew. Keep hurdles low and on a soft floor or grass.",
                 tweaks: [.little("Step over the hurdles and crawl the tunnel holding your hand. Lay hurdles flat on the floor at first."),
                          .big("Jump with feet together, time each lap, then let him move the pieces and design his own course.")],
                 source: "PBS KIDS for Parents pool noodle obstacle course; Happy Toddler Playtime pool noodle ideas"),
        Activity("s-noodle-ring", "Noodle ring toss", "🎯", ages: 18...72, minutes: 15, place: .either, energy: .active,
                 skills: [.movement, .thinking],
                 materials: ["2 pool noodles", "Duct tape", "An upside-down chair, a broom in a bucket, or a kids' cone"],
                 steps: ["Bend each noodle into a circle and tape the ends together to make big rings.",
                         "Stand the post up: chair legs up, or a broom handle in a bucket.",
                         "Take turns tossing the rings over the post. Step back after each ringer."],
                 why: "Aiming and throwing build hand-eye coordination; taking turns is practice for waiting.",
                 spots: [.home, .park], setup: .diy,
                 safety: "Toss at the post, never at each other. Keep the bucket and broom steady so they don't tip.",
                 tweaks: [.little("Stand right next to the post and drop the ring over it. Cheer every try."),
                          .big("Mark a throw line with tape, keep score, and add a second post worth more points.")],
                 source: "Happy Toddler Playtime pool noodle activities; HealthyChildren.org (AAP) play tips for preschoolers"),
        Activity("s-sock-hoops", "Sock basketball", "🧦", ages: 12...72, minutes: 10, place: .inside, energy: .active,
                 skills: [.movement, .thinking],
                 materials: ["Rolled-up socks", "A laundry basket"],
                 steps: ["Roll pairs of socks into balls.", "Set the laundry basket a few steps away.", "Shoot, collect, repeat. Fold the laundry after, together."],
                 why: "A no-cost ball game that works in any room, and it makes laundry time playtime.",
                 spots: [.home], styles: [.together, .solo], setup: .ready,
                 tweaks: [.little("Drop the socks in from right above the basket, then one step back."),
                          .big("Move the basket further, count baskets out loud, or call a color to shoot next.")],
                 source: "HealthyChildren.org (AAP): 10 no-cost, screen-free activities for preschoolers (balls and buckets)"),
        Activity("s-simon", "Simon says", "🙋", ages: 18...72, minutes: 10, place: .either, energy: .active,
                 skills: [.language, .movement, .social],
                 steps: ["Call out moves: touch your nose, hop, spin, freeze.", "Only do it when you hear \"Simon says\".", "Let the kids take a turn being Simon."],
                 why: "Listening and stopping on cue build focus and self-control, which preschool asks a lot of.",
                 spots: [.home, .walk, .playground, .park], setup: .ready,
                 tweaks: [.little("Skip the trick: it's just \"copy me\". Keep moves simple, like clap or stomp."),
                          .big("Add the trick, speed up, and let him be Simon for his little brother.")],
                 source: "HealthyChildren.org (AAP): 10 no-cost, screen-free activities for preschoolers; Harvard Center on the Developing Child, executive function activities"),
        Activity("s-limbo", "Broomstick limbo", "🧹", ages: 24...72, minutes: 10, place: .inside, energy: .active,
                 skills: [.movement],
                 materials: ["A broom or a pool noodle", "2 chairs (or a second grown-up)", "Music"],
                 steps: ["Rest the broom across two chair seats, or a grown-up holds each end.", "Put on music and walk under it.", "Lower it a notch each round."],
                 why: "Bending, balancing and a silly song: a quick energy burn on a cold day.",
                 spots: [.home], setup: .few,
                 tweaks: [.little("Keep it high and let him walk or crawl under: crawling counts."),
                          .big("Lean back limbo-style, and see how low he can go without touching.")],
                 source: "HealthyChildren.org (AAP): 10 no-cost, screen-free activities for preschoolers"),
        Activity("s-big-box", "Big box play", "📦", ages: 12...72, minutes: 30, place: .inside, energy: .calm,
                 skills: [.creative, .thinking],
                 materials: ["A big cardboard box", "Crayons or markers", "A box cutter (grown-up only)"],
                 steps: ["Grown-up pulls out staples and tape, and cuts a door and a window.", "Hand over crayons.", "Step back: it's a car, a house or a rocket, their call."],
                 why: "Open-ended things like boxes keep kids playing on their own longer than toys that do one thing.",
                 spots: [.home], styles: [.solo, .together], setup: .diy,
                 safety: "Only a grown-up cuts. Pull out staples and loose tape before handing it over.",
                 tweaks: [.little("In and out, peekaboo through the window, push toys inside."),
                          .big("Decorate it, give it a name, and build a second box to connect as a tunnel.")],
                 source: "PBS KIDS for Parents, encouraging independent play; Lovevery on independent play"),
        Activity("s-busy-basket", "Their own play basket", "🧺", ages: 12...72, minutes: 10, place: .inside, energy: .calm,
                 skills: [.thinking, .creative],
                 materials: ["A basket that only comes out at play-alone time", "4–5 open-ended things: containers and lids, blocks, animal figures, scarves"],
                 steps: ["Fill the basket and set them up where they can see you (next to the kitchen works).",
                         "Say what you're doing: \"I'm cooking. I'll check on you when the timer beeps.\"",
                         "Start with 5 minutes and add a little more each time.",
                         "Swap what's in it every week so it stays new."],
                 why: "A few choices, a special basket and short, growing stretches help toddlers and preschoolers learn to play on their own.",
                 spots: [.home], styles: [.solo], setup: .few,
                 safety: "Nothing small enough to swallow for the little one: if it fits through a toilet paper tube, it's too small.",
                 tweaks: [.little("About 5 minutes is a toddler's attention span. Big pieces only."),
                          .big("Aim for 10–15 minutes, and add a challenge: \"Build a zoo for the animals.\"")],
                 source: "PBS KIDS for Parents, encouraging independent play for toddlers and preschoolers; Lovevery on independent play; HealthyChildren.org choking prevention"),

        // Walking
        Activity("s-follow-leader", "Follow the leader walk", "🦆", ages: 18...72, minutes: 10, place: .outside, energy: .active,
                 skills: [.movement, .social],
                 steps: ["The leader picks a silly way to move: duck walk, tiptoes, giant steps, backward.", "Everyone copies.", "Swap leaders at each corner or driveway."],
                 why: "Turns the walk to the park into the game, and being the leader is a big deal for a little kid.",
                 spots: [.walk, .park, .playground], setup: .ready,
                 safety: "On a sidewalk, the leader stays on the sidewalk. Hold hands near driveways and streets.",
                 tweaks: [.little("Keep moves he can copy: stomp, tiptoe, flap your arms."),
                          .big("Let him lead, and give him a rule: he has to change the move at every driveway.")],
                 source: "Tinybeans, what to do with toddlers on a walk; Gryphon House walk-and-learn activities"),
        Activity("s-spot-count", "Spot and count", "🔢", ages: 18...72, minutes: 15, place: .outside, energy: .calm,
                 skills: [.thinking, .language],
                 steps: ["Pick one thing before you go: dogs, red cars, mailboxes, flags.", "Shout when you see one and count up.", "Guess how many you'll see on the way home."],
                 why: "A walking version of the license plate game: spotting, counting and guessing.",
                 spots: [.walk, .car], setup: .ready,
                 tweaks: [.little("Just point and name: \"Dog!\" You do the counting out loud."),
                          .big("He keeps the count, then guesses the number for the trip home and checks.")],
                 source: "Tinybeans, what to do with toddlers on a walk; Scholastic, teachable moments on a walk around the block"),
        Activity("s-balance-walk", "Balance beam walk", "🤸", ages: 18...72, minutes: 10, place: .outside, energy: .active,
                 skills: [.movement],
                 steps: ["Find a line to walk on: a crack in the path, a park edging board, a low wall.", "Walk it heel to toe, arms out like a plane.", "Try backward or sideways."],
                 why: "Balance practice is everywhere on a walk, and kids love being up high.",
                 spots: [.walk, .park, .playground], setup: .ready,
                 safety: "Hold a hand on anything higher than knee height. Never walk along a curb next to traffic.",
                 tweaks: [.little("Hold both hands, or walk a crack on the ground instead of anything raised."),
                          .big("Walk it alone, then backward, then carrying something.")],
                 source: "Tinybeans, what to do with toddlers on a walk"),
        Activity("s-listen-walk", "Stop and listen", "👂", ages: 15...72, minutes: 5, place: .outside, energy: .calm,
                 skills: [.senses, .language],
                 steps: ["Stop somewhere quiet.", "Close your eyes for a slow count of ten.", "Name every sound you heard: birds, a truck, wind, a dog."],
                 why: "Listening on purpose calms everyone down and gives you lots of words to name together.",
                 spots: [.walk, .park, .playground], setup: .ready,
                 tweaks: [.little("Cup your ear, whisper \"What's that?\" and name it for him."),
                          .big("Count the sounds on his fingers and guess what made each one.")],
                 source: "Penn State Better Kid Care, Let's Take a Walk; NAEYC, turn any walk into a nature walk"),

        // Playground and park
        Activity("s-swing-five", "Swing high-five", "🙌", ages: 12...72, minutes: 10, place: .outside, energy: .active,
                 skills: [.movement, .social],
                 steps: ["Stand beside the swing's path, never in it.", "Hold one hand out at arm's length where their feet reach at the top of the swing.", "They stretch a foot or hand to tap it each time they swing up."],
                 why: "Timing a reach to a moving target is real coordination work, and they'll want to do it a hundred times.",
                 spots: [.playground], setup: .ready,
                 safety: "Stand off to the side, never straight in the swing's path. The little one uses a bucket swing.",
                 tweaks: [.little("Bucket swing, small pushes, and he taps your hands with his feet."),
                          .big("He pumps his own legs to reach you: show him \"legs out going up, tuck coming back\".")],
                 source: "CPSC Public Playground Safety Handbook (swing safety and age-matched equipment)"),
        Activity("s-slide-ball", "Ball down the slide", "🎾", ages: 12...60, minutes: 10, place: .outside, energy: .active,
                 skills: [.movement, .thinking],
                 materials: ["A ball or a toy car"],
                 steps: ["One kid sends the ball down the slide from the top.", "The other catches it at the bottom.", "Swap places. Race two balls: which is faster?"],
                 why: "Sending and catching, guessing which will win, and the boys work as a team.",
                 spots: [.playground], styles: [.together, .solo], setup: .few,
                 safety: "Don't ride down the slide with a toddler on your lap: research presented to the AAP found this is a common way little ones break a leg. Clear the bottom before anyone slides.",
                 tweaks: [.little("He's the catcher at the bottom, sitting off to the side."),
                          .big("He's the sender at the top and calls \"Ready, set, go!\"")],
                 source: "Study presented at the 2017 AAP National Conference on slide leg fractures (via ScienceDaily)"),
        Activity("s-monster-chase", "Slow-motion monster", "👹", ages: 18...72, minutes: 10, place: .outside, energy: .active,
                 skills: [.movement, .social],
                 steps: ["You're the monster and you can only move in slow motion.", "The slide (or a bench) is safe base.", "Growl, stomp after them, and let them escape. Swap: now they're the monster."],
                 why: "Running, dodging and a bit of thrill, with you setting the speed so nobody gets knocked over.",
                 spots: [.playground, .park], setup: .ready,
                 tweaks: [.little("Crawl after him slowly. Being caught for a hug is half the fun."),
                          .big("Add a rule: he can freeze you by shouting \"Freeze!\" once per round.")],
                 source: "KidsHealth (Nemours), active play for preschoolers"),
        Activity("s-sand-bakery", "Sandbox bakery", "🧁", ages: 18...72, minutes: 20, place: .outside, energy: .calm, mess: 1,
                 skills: [.creative, .language, .social],
                 materials: ["A bucket, cups, a spoon (a muffin tin is great)"],
                 steps: ["They pack wet sand into cups and flip out \"cakes\".", "Order something: \"Two chocolate cupcakes, please.\"", "Then sit on a bench and let them run the bakery."],
                 why: "Pretend play with a job to do keeps them busy on their own, and ordering is great language practice.",
                 spots: [.playground, .park], styles: [.together, .solo], setup: .few,
                 safety: "Check the sandbox for anything sharp first. Wash hands after.",
                 tweaks: [.little("Fill and dump is the whole game for now. Name it: \"full\", \"empty\", \"pour\"."),
                          .big("He takes orders and counts the cakes out, and charges you in leaves.")],
                 source: "HealthyChildren.org (AAP), play tips for preschoolers (pretend play)"),
        Activity("s-london-bridge", "London Bridge", "🌉", ages: 18...72, minutes: 10, place: .either, energy: .active,
                 skills: [.movement, .social, .language],
                 steps: ["Two grown-ups hold hands up high to make a bridge.", "Kids walk under while everyone sings \"London Bridge is falling down\".", "On \"my fair lady\", lower your arms and catch whoever's under."],
                 why: "A song, a chase and a gentle catch: a classic for both parents and both boys.",
                 spots: [.home, .park, .playground], needsTwo: true, setup: .ready,
                 tweaks: [.little("Walk him under holding his hand the first few times."),
                          .big("Let him and one grown-up be the bridge, and catch his brother.")],
                 source: "KidsHealth (Nemours), active play for preschoolers"),
        Activity("s-parachute", "Blanket parachute", "🪂", ages: 12...72, minutes: 10, place: .either, energy: .active,
                 skills: [.movement, .social],
                 materials: ["A flat sheet or a light blanket", "A soft ball or stuffed animal"],
                 steps: ["Two grown-ups hold the corners of a sheet.", "Bounce a ball or stuffed animal on it, gently, then high.", "Lift it up like a tent and let the boys run under before it floats down."],
                 why: "Watching, grabbing and running under together: both ages get the same thrill.",
                 spots: [.home, .park], needsTwo: true, setup: .few,
                 safety: "Light sheet only, and never wrap a child in it or let it cover a face for more than a second.",
                 tweaks: [.little("He sits under the slow \"rain\" of the sheet coming down."),
                          .big("He holds one edge with you and counts \"1, 2, 3, up!\"")],
                 source: "Lurie Children's early childhood physical activity toolkit"),

        // Car
        Activity("s-wrong-word", "Wrong word rhymes", "🎵", ages: 18...72, minutes: 5, place: .either, energy: .calm,
                 skills: [.language],
                 steps: ["Say or sing a nursery rhyme he knows, with one word swapped: \"Twinkle twinkle little car\".", "He catches the mistake and says the right word.", "Then he gets to trick you."],
                 why: "Catching a wrong word shows he's really listening to the sounds of words, an early reading skill.",
                 spots: [.car, .walk, .home], setup: .ready,
                 tweaks: [.little("Just pause before the last word and let him fill it in."),
                          .big("Swap two words per line, or make the swaps rhyme.")],
                 source: "Lovevery, 10 no-materials games for car rides"),
        Activity("s-whats-same", "What's the same?", "🟦", ages: 24...72, minutes: 5, place: .either, energy: .calm,
                 skills: [.thinking, .language],
                 steps: ["Name three things that share something: blueberries, the sky, a car → blue.", "He guesses what's the same.", "Then he picks three for you."],
                 why: "Grouping and sorting in your head is early math and science thinking.",
                 spots: [.car, .walk, .home], setup: .ready,
                 tweaks: [.little("Make it \"find something blue\" out the window instead."),
                          .big("Use trickier groups: things with wheels, things that are cold, animals that fly.")],
                 source: "Lovevery, 10 no-materials games for car rides"),
        Activity("s-who-says", "Who says that?", "🐮", ages: 12...72, minutes: 5, place: .either, energy: .calm,
                 skills: [.language, .social],
                 steps: ["Make an animal sound.", "Everyone guesses the animal.", "The big brother makes a sound for the little brother to guess."],
                 why: "Sounds before words for the little one, and a proud teacher job for the big one.",
                 spots: [.car, .home, .walk], setup: .ready,
                 tweaks: [.little("Pair the sound with the name: \"Moo! Cow says moo.\" Soon he'll answer."),
                          .big("Try harder ones (an owl, a seal) or give a clue: \"I live in the ocean.\"")],
                 source: "Psychology Today, games to play with toddlers and preschoolers in the car"),
        Activity("s-window-watch", "Window watch list", "👀", ages: 24...72, minutes: 15, place: .either, energy: .calm,
                 skills: [.thinking, .language],
                 steps: ["Before you drive, give each boy three things to watch for: a bus, a dog, a flag.", "He shouts when he sees one.", "Keep a tally at red lights."],
                 why: "Gives them a job for the whole ride that doesn't need you to lead.",
                 spots: [.car], styles: [.solo, .together], setup: .ready,
                 tweaks: [.little("One thing to find, something common like a truck."),
                          .big("Three things, and one rare one worth double.")],
                 source: "Lovevery, 10 no-materials games for car rides; Pathways.org car games"),
        Activity("s-fill-song", "Finish the song", "🎤", ages: 15...72, minutes: 5, place: .either, energy: .calm,
                 skills: [.language],
                 steps: ["Sing a song he knows.", "Stop before a word: \"The wheels on the bus go round and…\"", "He fills it in. Swap: he stops, you finish."],
                 why: "Filling in the missing word is how toddlers start to sing along, and it works without looking back from the driver's seat.",
                 spots: [.car, .home, .walk], setup: .ready,
                 tweaks: [.little("Stop only at the last word of a line, the one that rhymes."),
                          .big("He picks the songs and stops you in odd places.")],
                 source: "Lovevery, 10 no-materials games for car rides"),
    ]
}
