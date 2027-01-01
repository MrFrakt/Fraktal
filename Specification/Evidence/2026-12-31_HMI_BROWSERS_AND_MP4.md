# Web HMI in Firefox and Edge, and field-note video as MP4: 2026-12-31

Windows 11, one PC, release build of the web HMI (Flutter 3.47.5) with the built-in simulation. No PLC, gateway, phone, tablet or Safari was used.

## Firefox and Edge against Chrome

The setup wizard, eight pages and a reload were driven by the same script in Firefox 162, Edge 159 and Chrome 158. The texts were equal and the pictures differed in at most 0.02 % of the pixels. Each ran at 60 frames per second and contacted no outside host.

The WebAssembly build also works in Edge. Firefox falls back to JavaScript.

One small finding, the same in all three: when the wizard's card shrinks, the positions reported to a screen reader stay 52 pixels off until the next change.

## Field-note video

Before, the browser chose the format, so a note could hold a video that other devices did not play. Now the HMI records only MP4 with H.264.

| Check | Result |
| --- | --- |
| Recording in Chrome, in Edge and in the WebAssembly build | MP4 with H.264 (`avc1`), 1280 x 720, about 5 s |
| Playback of a recording | In the app, in Firefox and in the Windows media player |
| Recording in Firefox | Not possible there; the HMI says so and offers a photo or another browser |
| Widget tests of the camera page | 3 of 3 passed |

**The recordings ran with a simulated camera and `--disable-gpu`.** With this PC's graphics card, Chrome and Edge fail to record a camera as MP4 even on a page without the HMI. A real camera, and a PC whose graphics card encodes H.264, were not tested.
