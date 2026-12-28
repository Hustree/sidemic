# First-launch flow

It makes the app feel like the user's own and gets them to a working mic quickly. Everything is optional, and nothing here blocks the app.
It follows DESIGN_SYSTEM.md: native controls, monochrome default, no illustrations, no feature slides.

## Steps
| Step | Heading | Supporting text | Actions |
|---|---|---|---|
| Splash | the wordmark | none | Tap anywhere to continue |
| Welcome | Let's make this yours. | Your iPhone is about to become your Mac's microphone. First, a few things to set up. | Get Started, Skip Setup |
| Name | What should we call you? | A first name or nickname is fine. It stays on this iPhone. | Continue, Skip, Back |
| Appearance | Make yourself at home. | Pick a look. You can change it any time in Settings. | Continue, Back |
| Mic | Say something. | Your voice lights the grille. Nothing is sent or recorded. | Try the Mic, then Continue. Skip, Back |
| Ready | You're all set, {name}. Without a name: You're all set. | Next, connect your Mac. | Connect Your Mac |

"Connect Your Mac" opens the normal not-paired screen, which holds the pairing steps. The pairing steps are not repeated in this flow.

## Splash
The idea: a microphone hears its first sound.
- **Hear:** the unlit grille fills the screen. One sound arrives at the centre and lights the holes outward once, then they settle.
- **Reveal:** the lit holes stream across from left to right, and the wordmark appears behind them letter by letter, ending solid and still.
  The whole sequence takes under 2 seconds, plays once and never loops. Ink only, not the accent.
- **Wordmark:** the display name in the state-word style (heavy, expanded system font), one line, scaled to fit, read from the display-name constant so any name works.
- **Instruction:** the solid SF Symbol `hand.tap.fill` to the left of "Tap anywhere to continue", centred above the bottom safe area. It is visible from the first frame,
  because the tap works from the first frame. One gentle fade in; no pulsing.
- A tap at any moment, even mid-reveal, goes straight to Welcome. Further taps do nothing. It never advances by itself.
- With Reduce Motion the finished wordmark over the still grille shows at once. VoiceOver gets one button: the app name, then "Continue".
- The launch screen has the same background colour, so there is no flash before the first frame.
- This is a scripted moment, the one exception to "the grille is driven only by real mic level". It must not suggest the mic is on.

It shows on the first launch and when onboarding is replayed. Returning users never see it.

## Replay from Settings
A normal, non-destructive row, "Replay Onboarding", with a native alert. Title: "Replay Onboarding?" Message: "Would you like to go through the onboarding
experience again?" Actions: Cancel, Replay.
- It starts from the splash with the saved name and appearance filled in. Changes save as they are made, as in the first run.
- It never removes the pairing, name, appearance or any other setting. Skip on the Name step keeps the saved name.
- It can be left at any step with Close, which returns to the app. Quitting midway does not bring it back at the next launch.
- If the mic is live, replay first says "This stops the microphone." in the alert message and stops it on Replay.
- When already paired, the last button is "Enter the App" and the text is "Everything is ready."

## State
An explicit `OnboardingStep` enum (splash, welcome, name, appearance, mic, ready) in one ordered list, and a pure reducer: (state, event) to state. Adding or removing
a step changes the list and its view only. A first run and a replay are separate modes. `onboardingVersion` is stored on completion; a later version may show only its new
step, and never the whole flow again. If the app closes during the splash or Welcome, it resumes at Welcome.

## Rules
- **Name:** one native text field, focused on arrival, `textContentType(.nickname)`, words capitalised, submit label Continue. Trim and collapse whitespace, limit to
  40 characters. Continue with an empty field shows "Enter a name, or tap Skip." below it. Skip stores nothing. There is no separate first name field: one name is all we use.
- **Appearance:** reuses the exact control and live preview from Settings. A choice applies at once and is saved. Monochrome and System are preselected.
- **Mic:** the real mic check on the real grille, in ink and never in the accent. The system permission prompt appears only after Try the Mic. If denied, say how to
  allow it later and let them continue. Leaving the step releases the mic.
- **Back** keeps everything entered. Progress is plain text for VoiceOver only, with no dots or counters on screen.
- A pairing link opened during setup goes straight to the pairing confirmation. After confirming, setup is marked complete.
- People who already have a pairing never see this flow. Closing the app midway returns to the same step.

## Using the name
Only two places: the Ready step, and one quiet line on the main screen while the mic is Off ("Good morning, Joshua." by local time; nothing without a name).
Never while Live or Muted, where the state must stand alone. Never in errors, and never sent to the Mac or anywhere else.

## Data
UserDefaults through one `Preferences` type behind a protocol: `preferredName`, `appearanceMode`, `accentColor`, `onboardingStep`, `onboardingCompletedAt`, `onboardingVersion`.
Settings lets the user edit or clear the name, change appearance, and replay onboarding.

## Left out on purpose
- Notifications: the app sends none, so it must not ask.
- Language: iOS already has a per-app language setting, and the app is in English only for now.
- Goals, experience level and content preferences: nothing in the app would change with the answers.
- Feature slides and a product tour: the app has one main screen, and trying the real mic explains it better than tooltips would.
- A second name field: one name is all the app uses.

## Tests
New user, every step skipped, name with spaces or only spaces, very long name, Back keeps the name, resume midway, returning paired user, pairing link during setup,
mic denied, appearance saved and restored, name cleared in Settings, greeting by hour and without a name. Check each step on small and large iPhones,
light and dark, accessibility text sizes with the keyboard open, and VoiceOver order.
Splash: tap on the first frame, tap mid-reveal, rapid taps advance once, Reduce Motion, not shown to returning users. Replay: Cancel changes nothing, values are filled in,
pairing and preferences survive finishing, skipping, closing and quitting midway, starting while live, paired and unpaired endings.
