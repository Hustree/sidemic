# SideMic Support

Contact: see https://joshua-bascos.vercel.app/sidemic

## What you need

- An iPhone with iOS 17 or later
- A Mac with macOS 14 or later
- Both on the same local network
- The free SideMic app for Mac: https://joshua-bascos.vercel.app/sidemic

## Set up

The automatic switch to SideMic and the Show log button described below are not in the 1.0.0 Mac download. With 1.0.0, choose SideMic as the microphone yourself.

Run the SideMic installer on your Mac, then open SideMic. It shows a code. Open SideMic on the iPhone, tap Scan to connect and point at the code. Then start the mic. Your Mac asks whether to use your iPhone as its microphone: click Switch. If your meeting or recording app has its own microphone setting, choose SideMic there.

## Common problems

**The iPhone keeps searching.** Check that the Mac app is open and both devices are on the same network. Guest and public Wi-Fi often block devices from seeing each other. A VPN can do the same.

**Local network access is off.** On iPhone, open Settings, Apps, SideMic and turn on Local Network. On Mac, open System Settings, Privacy & Security, Local Network.

**Microphone access is off.** On iPhone, open Settings, Apps, SideMic and turn on Microphone.

**Camera access is off.** On iPhone, open Settings, Apps, SideMic and turn on Camera, or scan the code with the Camera app and tap the SideMic link. Scanning inside SideMic is safer.

**SideMic is not in my app's microphone list.** Quit and reopen that app. If it is still missing, restart the Mac.

**No sound on the Mac.** Check that the iPhone says Live, not Muted, and that the app on the Mac has SideMic selected.

**The Mac does not switch to SideMic.** Click SideMic in the menu bar and look under When your iPhone connects. Choose Ask to switch or Switch automatically.

**Something else.** Click SideMic in the menu bar, then Show log, and send us that file. It lists connections and errors, never audio.

## Remove SideMic

On the iPhone, open Settings, tap Unpair, then delete the app. On the Mac, quit SideMic, open Terminal and run these two lines. The first asks for your Mac password, and sound stops for a moment after the second.

    sudo rm -rf /Applications/SideMic.app /Library/Audio/Plug-Ins/HAL/SideMic.driver
    sudo killall coreaudiod

Your pairing, settings and, in later versions, a small log stay on the Mac. The [README](../README.md#uninstall) shows how to remove them.

[Privacy policy](https://joshua-bascos.vercel.app/sidemic/privacy)

iPhone and Mac are trademarks of Apple Inc., registered in the U.S. and other countries and regions.
