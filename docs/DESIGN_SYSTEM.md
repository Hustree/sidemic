# SideMic design system

This is the source of truth for every screen. A new visual decision is added here in the same commit that uses it.

## Brand
SideMic is a piece of desk hardware that happens to live on an iPhone. It is for people on calls all day who want a better mic
and certainty about whether they can be heard. Personality: calm, exact, solid. Someone glancing from a metre away must know
one thing: can they hear me or not?

## Signature elements
- **The grille.** A precise field of round perforations, like the face of a desk microphone, fills the main screen. It is the level
  meter: the voice lights holes outward from the centre. Driven only by real mic level, never by a decorative loop. The one scripted exception is the splash in ONBOARDING.md.
- **The tally.** One word in large type (Live, Muted, Off) with a solid bar beside it, like a broadcast tally light. The bar is full and
  solid when live, a hollow outline when muted, and absent when off. State is readable by word and shape with no colour at all.

The app icon is the Frame mic and the text logo is Heavy wide (`design/README.md`). The Mac panel uses a small grille.

## Colour tokens
Views use tokens only. No literal colours in feature code.

| Token | Light | Dark |
|---|---|---|
| primaryBackground | #F4F4F2 | #141414 |
| secondaryBackground | #E9E9E6 | #1F1F1F |
| primaryText | #1A1A1A | #F2F2F0 |
| secondaryText | #5C5C59 | #A6A6A2 |
| separator | #D2D2CE | #333333 |
| grilleHole | primaryText at low opacity | primaryText at low opacity |
| primaryAccent | user's accent, default primaryText | user's accent, default primaryText |
| secondaryAccent | primaryAccent at reduced emphasis | primaryAccent at reduced emphasis |
| success, warning, error | system semantic colours, always with words and a symbol | same |

The default is monochrome. The accent colours lit holes, the live tally, the main button, toggles and links. Muted, Off and the mic check
never use the accent: the accent on the grille means audio is leaving this phone. Adjust a value if a text pair misses WCAG AA, and record it here.

## Personalisation (iPhone app)
Settings has an Appearance screen, using native controls:
- Interface: System, Light, Dark.
- Accent: Monochrome (default), Purple, Blue, Green, Teal, Orange, Red, Pink, and Custom through the system `ColorPicker`.
- A live preview of the real grille and tally in the current choice, and Restore Default.

Changes apply at once and persist. Each preset has separate light and dark values. The theme layer adjusts any accent, including custom ones, until it
has at least 3:1 contrast against the background, and picks a readable label colour (4.5:1) for text on a filled accent. This is tested logic.
The Mac panel stays monochrome and follows the system appearance.

## Type
System font only, through text styles, with full Dynamic Type. The state word is the one display size: heavy weight, expanded width.
Body regular, one emphasised weight for actions. Sentence case. No uppercase micro-labels.

## Space and shape
Spacing steps: 4, 8, 12, 16, 24, 32, 48. Screen margin 24. Corner radius 14 for the main controls, system default elsewhere. Text is left-aligned.
No cards on the main screen. Settings and Appearance use the native grouped list.

## Icons
One small custom family, solid and filled, drawn for SideMic as clean SVG on a 24 x 24 grid with consistent corners and weight, stored in the asset
catalog as template images with vector data preserved: `mic`, `mic-muted`, `mac`, `stop`, `unpaired`, `scan`. Shapes borrow the round holes and capsule of the grille.
Draw one only if a screen uses it. System conventions (settings gear, chevrons, share, close, warnings) stay SF Symbols, filled where a filled form exists.
No emoji. Never sparkles, stars, magic wands or icons inside coloured circles.

## Motion and touch
- Mute is the most important control while live: large, in thumb reach, usable without looking, with a firm haptic. Start and stop are separate and deliberate.
- Unmuting opens the grille from the centre. Muting closes it at once, because a mute must never look slow.
- With Reduce Motion, the grille changes brightness without spreading. Nothing moves unless the state or the voice changes.

## Accessibility
Targets at least 44 pt, no clipping at accessibility text sizes, Increase Contrast respected, one VoiceOver summary for the grille and tally, state never by colour alone.

## States that must be designed
Not paired, mic check, confirm pairing, off, searching, live, muted, connection lost and retrying, call interruption, microphone denied,
local network denied, no Wi-Fi, invalid pairing link. Each says what happened and what to do next.

## Writing
Short, plain, specific. No marketing phrases, invented numbers or invented claims.

## Never
Default purple or blue-purple palettes, gradients, glows, blur panels, blobs, nested cards, dashboard grids, pills and badges, shimmer, pulsing, decorative icons,
onboarding carousels or feature slides (the first-launch flow is defined in ONBOARDING.md). Purple appears only when the user picks it.

## Review before a screen is done
Look at the screenshot. Could it belong to a hundred other apps? Is anything only decoration? Is the state readable from a metre away in monochrome?
Does it hold in Light, Dark, every accent and large text? Would an experienced product designer present it? If not, revise and look again.

## Decisions made on the iPhone
Code: `iOS/App/DesignSystem/Theme.swift` holds every colour value. `SourceRuleTests` fails on a literal colour elsewhere.

- **Grille light.** Lit holes answer "can they hear me", so they light only when live (accent) or during a mic check
  (secondaryText). Searching, lost, paused and error states keep the grille dark. Muted shutters every hole into a flat slot.
- **Tally bar** sits to the left of the state word and only exists for Live (solid) and Muted (outline).
- **State words:** Off, Starting, Searching, Live, Muted, Lost, Paused, No Wi-Fi, No mic, Blocked, Testing, Not paired,
  Pair?, Bad code, Not saved, Scan, No camera.
- **Links.** A pairing link that opens the confirm or error screen stops the mic first, because those screens cover Mute and
  Stop. A confirm screen reached from a link says so and asks the user to continue only after scanning their own Mac.
- **Controls.** The big key is Start mic, then Mute or Unmute (outlined while muted). Stop mic is a smaller framed button above it.
  When iOS access is off the key becomes Open Settings.
- **accentText** (links) is the accent adjusted to 4.5:1, since 3:1 is not enough for body text.
- **toggleTint** is the accent adjusted to 3:1 against white so the switch knob stays visible.
- **Increase Contrast** makes secondaryText equal primaryText, darkens separators, and raises accent to 4.5:1 and accentText to 7:1.
- **secondaryAccent** is not defined yet because no screen needs it. error uses the system destructive role; warning is system orange.
- Orange light is #B35000 and pink light is #BE2C6A.

### Mac pairing code
- The code holds the key. It shows by itself only until an iPhone has connected once. After that the panel and the window show it
  only when asked, and it is hidden again the next time the menu opens or closes, so a shared screen does not give it away.

### Mac microphone prompt
- When the iPhone goes live, a small panel at the top right asks before the Mac's input changes. It never takes the keyboard from the app in use.
- "Don't ask again" makes it automatic. Then a note says what happened, with Undo, and leaves after 6 seconds.
- The earlier microphone comes back 5 seconds after the iPhone stops, so a short Wi-Fi drop does not move the input.
- A microphone the user picks by hand is never changed.

### Preset accents
Contrast is against primaryBackground. Text on a filled accent is white in light and black in dark, all at least 5:1.

| Accent | Light | Ratio | Dark | Ratio |
|---|---|---|---|---|
| Monochrome | #1A1A1A | 15.8 | #F2F2F0 | 16.4 |
| Purple | #6B3FD4 | 5.8 | #A98BFF | 6.9 |
| Blue | #1F5FD0 | 5.3 | #6EA2FF | 7.3 |
| Green | #1E7A3C | 4.9 | #4ECB71 | 8.9 |
| Teal | #00707A | 5.3 | #3CC7D0 | 9.0 |
| Orange | #B35000 | 4.7 | #FF9A3D | 8.7 |
| Red | #C42B2B | 5.1 | #FF6B63 | 6.6 |
| Pink | #BE2C6A | 5.1 | #FF7AB2 | 7.6 |

secondaryText on primaryBackground is 6.1 (light) and 7.5 (dark).

### First launch
- Splash: the sound is drawn as a voice across the grille, one column per step of the lattice, spreading from the centre. A filled circle growing from the middle
  looked like a screen wipe, so it was dropped. The same voice then travels on as a short stream that leaves whole letters behind it.
- The strip that holds "Tap anywhere to continue" has no holes.
- Name step: Skip sits in the navigation bar, so it stays reachable with the keyboard up on a small iPhone. The field takes focus on the way in only:
  raising the keyboard again after Back left Continue hidden under it.
