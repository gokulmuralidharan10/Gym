# Gym

A workout app for iPhone and Apple Watch: log sets, run timed core sessions and follow a plan that adjusts to your results.

![Today, logging a set, the core timer and progress](docs/screens.jpg)

## Run it

You need a Mac with Xcode 26.1 or later, and an iPhone on iOS 26.1 or later.

1. Open `Gym.xcodeproj`.
2. Select the **Gym** project, then **Signing & Capabilities**. Choose your team for the Gym, GymWidgets and GymWatch targets.
3. If Xcode says the bundle identifier is taken, replace `com.gokulmuralidharan.gym` with your own in all three targets. Keep the `.widgets` and `.watch` endings, and update **WKCompanionAppBundleIdentifier** in GymWatch to match the main app.
4. Pick your iPhone or a simulator and press Run.

To see the app with sample data, add `-demo` under **Product > Scheme > Edit Scheme > Run > Arguments**. Demo data is never saved over your own.

## What it does

- **Logging.** One exercise at a time, with last results filled in and a rest timer after each set.
- **Core timer.** Five ready-made routines plus your own, with spoken cues, sounds and haptics that keep going when the phone is locked.
- **Three kinds of plan.** An adaptive plan, five fixed programs, and a coach that uses Apple's on-device model.
- **Progress.** Strength trends, weekly volume, sets per muscle and personal records.
- **Lock Screen and Dynamic Island** timers, with buttons to skip, extend or pause.
- **Apple Watch.** Log sets with the Digital Crown, run core routines and see your heart rate.
- **Siri and Shortcuts.** "Start my workout in Gym" and "Start abs in Gym".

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
| `App` | The iPhone and iPad app |
| `Shared` | Colours and the Lock Screen timer, used by the app and the widget extension |
| `Widgets` | The Lock Screen and Dynamic Island views |
| `Watch` | The Apple Watch app |
| `UITests` | Main flows, plus Apple's accessibility audit on each screen |

Run the engine tests with `swift test --package-path GymCore`. Every push also builds the app and runs the UI tests on GitHub Actions.
