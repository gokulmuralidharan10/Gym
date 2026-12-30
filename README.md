# GymAI

A workout app for iPhone: log sets, run timed core sessions and follow a plan that adjusts to your results.

![Today, logging a set, the core timer and progress](docs/screens.jpg)

## Run it

You need a Mac with Xcode 26.1 or later, and an iPhone on iOS 26.1 or later.

1. Open `Gym.xcodeproj`.
2. Select the **Gym** project, then **Signing & Capabilities**. Choose your team for the Gym and GymWidgets targets.
3. If Xcode says the bundle identifier is taken, replace `com.gokulmuralidharan.gym` with your own in both targets. Keep the `.widgets` ending.
4. Pick your iPhone or a simulator and press Run.

To see the app with sample data, add `-demo` under **Product > Scheme > Edit Scheme > Run > Arguments**. Demo data is never saved over your own.

## What it does

- **Your own plan.** Add your own exercises, link supersets, let exercises take turns, and get tips on order and balance. Share or load a plan with a code.
- **My Gym.** Say which machines it has and how it is laid out, and keep your entry code one tap away.
- **How to do it.** A moving drawing for every built-in exercise, drawn in code by `GymCore`, plus short tips.
- **Logging.** One exercise at a time, with last results filled in and a rest timer after each set.
- **Core timer.** Five ready-made routines plus your own, with spoken cues, sounds and haptics that keep going when the phone is locked.
- **Three kinds of plan.** An adaptive plan, five fixed programs, and a coach that uses Apple's on-device model.
- **Progress.** Strength trends, weekly volume, sets per muscle and personal records.
- **Lock Screen and Dynamic Island** timers, with buttons to skip, extend or pause.
- **Siri and Shortcuts.** "Start my workout in GymAI" and "Start abs in GymAI".

## How the adaptive plan decides

| What you logged | What comes next |
| --- | --- |
| Top of the rep range on every set | Add one small step of weight |
| Inside the range | Same weight, one more rep |
| Below the range twice in a row | Drop 10% and rebuild |
| Nothing for three weeks | Drop 10% to ease back in |
| Every fourth week | A lighter recovery week |

Fixed programs keep their written sets and reps, and your last weight.

## Layout

| Folder | Contents |
| --- | --- |
| `GymCore` | Exercises, plans, progression, timer, stats and storage, with unit tests. No UI. |
| `App` | The iPhone app |
| `Shared` | Colours and the Lock Screen timer, used by the app and the widget extension |
| `Widgets` | The Lock Screen and Dynamic Island views |
| `Watch` | An Apple Watch app saved for version 2. It has its own scheme and is not part of the iPhone build. |
| `UITests` | Main flows, plus Apple's accessibility audit on each screen |

Run the engine tests with `swift test --package-path GymCore`. Every push also builds the app and runs the UI tests on GitHub Actions.

To publish it, follow [docs/app-store.md](docs/app-store.md).
