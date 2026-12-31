# Publishing GymAI

Everything below needs your own Apple Developer account. No cable is needed.

## 1. Create the listing

1. Sign in at [App Store Connect](https://appstoreconnect.apple.com) and accept any agreements it shows under **Business**.
2. Register the bundle ID first: open the project in Xcode, choose your paid team for **Gym** and **GymWidgets**, and wait for the signing errors to clear.
3. In App Store Connect, choose **Apps**, then **+**, then **New App**. Pick iOS, English, the bundle ID `com.gokulmuralidharan.gym`, and any SKU, such as `gymai-1`.
4. If the name **GymAI** is taken, use one of the longer names below. The name under the icon can stay GymAI.

## 2. Upload the build

1. In Xcode, set the device menu at the top to **Any iOS Device**.
2. Choose **Product > Archive**.
3. In the window that opens, choose **Distribute App**, then **App Store Connect**, then **Distribute**.
4. Processing usually takes a few minutes to an hour. Apple emails you when it is done.

## 3. Install it with TestFlight

1. In App Store Connect, open the app's **TestFlight** tab.
2. Under **Internal Testing**, create a group and add yourself. Internal testers need no review.
3. Install **TestFlight** from the App Store on your iPhone, sign in with the same Apple account and install GymAI.

Test these before you submit, because they cannot be checked in a simulator:

- A core session with the phone locked, with sound and music playing
- The rest timer on the Lock Screen, including its buttons
- Saving a workout to Apple Health
- Asking the coach for a plan, then following it

## 4. Fill in the listing

| Field | Text |
| --- | --- |
| Name | GymAI |
| Other names to try | GymAI: Workout Planner, GymAI: Lift & Core Log |
| Subtitle | Workout log, plans & ab timer |
| Category | Health & Fitness |
| Keywords | `strength,lifting,sets,reps,core,abs,interval,tabata,planner,coach,muscle,dumbbell,barbell,tracker` |
| Support URL | https://github.com/gokulmuralidharan10/Gym/blob/main/docs/support.md |
| Privacy policy URL | https://github.com/gokulmuralidharan10/Gym/blob/main/docs/privacy.md |
| Copyright | 2026 and your name |
| Price | Your choice |

**Promotional text**

> Log every set, run timed core sessions and follow a plan that adjusts to what you actually lift. No account needed.

**Description**

> GymAI keeps your training simple. Open it, see today's workout and start lifting.
>
> KNOW WHAT TO DO
> Moving drawings show how to do every built-in exercise, with short tips. You can also pause them to see the start and finish.
>
> LOG FAST
> Big numbers you can read between sets. Your last results fill in on their own, and the rest timer starts when you finish a set.
>
> TRAIN YOUR CORE
> Five timed ab routines, or build your own. Spoken cues and sounds play over your music.
>
> FOLLOW A PLAN
> - An adaptive plan built for your goal, days and equipment. It suggests your next weight from what you logged.
> - Ready-made programs, including Push Pull Legs and a no-equipment plan.
> - Your own plan, with your own exercises, supersets and exercises that take turns. GymAI suggests a better order, and a code lets you share it.
> - Switch any time. A plan you have started keeps its place, so you can come back to it.
> - A coach you can ask for a plan in your own words. It runs on your iPhone and needs a device with Apple Intelligence turned on.
>
> SET UP YOUR GYM
> Choose the machines your gym has and put its areas in order. Plans use what is there, and tips help you walk less. Add a screenshot of your entry code to keep it one tap away.
>
> SEE PROGRESS
> Strength trends, weekly weight lifted, sets per muscle and personal records.
>
> MADE FOR IPHONE
> Lock Screen and Dynamic Island timers, Siri shortcuts and optional Apple Health saving. Supports VoiceOver, larger text, increased contrast and reduced motion.
>
> PRIVATE
> No account, no ads and no tracking. Your workouts stay on your iPhone.
>
> GymAI offers general fitness information, not medical advice. Talk to a doctor before starting a new exercise program.

**Screenshots:** upload the files in `docs/app-store` to the 6.9 inch iPhone slot. They show sample data.

The upload fills in empty fields. It also updates the description and screenshots when the ones in App Store Connect came from earlier versions of these files. Anything you wrote or added yourself is never replaced.

## 5. Answer the questions

- **App Privacy:** Data Not Collected.
- **Age rating:** answer the questionnaire honestly. The app has health and wellness topics, and a coach that writes text with an on-device model.
- **Export compliance:** already answered in the project. The app uses no encryption of its own.
- **Sign-in required for review:** No.

**Notes for the reviewer**

> No sign-in is needed. Answer the four setup questions to reach the main screen.
> Background audio: start a session in the Core tab, then lock the phone. Spoken and sound cues mark each work and rest period.
> Apple Health: turned on in Settings (the gear on the Today tab). The app only writes workouts.
> Gym pass: optional, in Settings, My Gym. The person adds a screenshot of a code they already have, and it stays on the device.
> Coach: Plan tab, then Coach. It uses Apple's on-device Foundation Models framework and needs Apple Intelligence. Suggested plans only use exercises from the app's own list, and the person reviews a plan before following it.

## 6. Submit

Select the build, choose **Add for Review**, then **Submit**. If Apple rejects it, the reason appears in App Store Connect and you can reply there.
