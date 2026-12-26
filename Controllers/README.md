# Arturia MiniLab 3

The two SuperCollider presets share one User Program on the MiniLab 3. Configure it once, then switch mappings from SuperCollider.

## Mapping window

After following the controller setup below, evaluate `Framework/Base.scd`, boot the server with `s.boot;`, and evaluate [MiniLab3.scd](MiniLab3.scd) followed by [MiniLab3UI.scd](MiniLab3UI.scd).

- **Connect** detects the USB MIDI port. Use **Scan** and pick an input if needed. The onscreen pads and sliders also work without an attached controller once the audio server is ready.
- **Load factory preset** loads Performance or Sequencer. Switch banks in the window or with **Shift + Pad 2** on the MiniLab.
- To remap a pad, choose **Select on click**, click a pad, then choose a sound, sequence, or section. Use **Test pad** to audition the assignment. To change the MIDI note, choose **Learn MIDI note** and strike the physical pad.
- Choose a knob's function from its menu. Click its **CC** button to select a specific sequence or sound in the target menu. For example, assign Step rate to your bass sequence, or Tone cutoff to a sound that exposes a cutoff control. Choose **Learn** and turn the physical knob to bind its CC. Learning a note or CC already assigned in the window swaps the two assignments.
- **Save map** stores the pad and knob assignments in a file. **Open map** restores them. Load your custom sounds and sequences before opening the map so those named targets are available.

The window listens on channels 10 for pads and 1 for knobs and keys. Use absolute CC mode for the knobs. Closing the window leaves the current mapping active.

## Set up the controller

1. Connect the MiniLab 3 by USB and open Arturia MIDI Control Center. Choose a User memory and enable it in Device Settings if needed.
2. Set the eight pads in each bank to send notes in momentary mode on MIDI channel **10**. Use notes **36–43** for Bank A and **44–51** for Bank B. These are the MiniLab 3's default pad note numbers. Keep the keyboard on MIDI channel **1**.
3. Set the five encoders below to send **absolute** CC values from 0 to 127 on channel **1**. Use the encoders labeled 1–5 beside the screen's main encoder.
4. Store the template to the chosen User memory using **Store to**. On the MiniLab 3, hold **Shift** and tap **Pad 3** to select that User Program. **Shift + Pad 2** changes pad banks.

See [Arturia's MiniLab 3 manuals and downloads](https://www.arturia.com/support/downloads-manuals/product/minilab-3) for MIDI Control Center.

| Encoder | CC | Control | Range |
| --- | --- | --- | --- |
| 1 | 21 | Shared clock tempo | 60–180 BPM |
| 2 | 22 | Step rate for the preset's sequences | 0.5×–2× |
| 3 | 23 | Bass tone frequency on pads and sequences | 55–880 Hz |
| 4 | 24 | Bass tone filter cutoff | 250–9,000 Hz |
| 5 | 25 | Preset output level | 0–100% |

Encoder 2 changes the preset's step spacing. Encoder 1 changes the framework BPM for all sequences on its shared clock. The keys play the same tone chromatically at MIDI note pitch. Cutoff and level also apply to the keys.

## Connect in SuperCollider

1. Check out the branch containing these changes and follow the [class setup](../README.md#quick-start). Evaluate `Framework/Base.scd`, then boot the server with `s.boot;`.
2. Once the server is ready, evaluate all of [MiniLab3.scd](MiniLab3.scd), then run:

```supercollider
~miniLab3.connect;
~miniLab3.selectPreset(\performance); // or \sequencer
```

If automatic selection prints a numbered port list, pass the index for **MiniLab 3 MIDI** to `connect`. Use the normal USB MIDI port. Arturia also exposes separate ports for DAW control and Analog Lab. Close MIDI Control Center if SuperCollider has trouble opening the device on Windows. Reconnect after unplugging with `~miniLab3.connect;`. Run `~miniLab3.disconnect;` to remove this module's MIDI responders and stop preset playback.

## Pad presets

| Pad | Performance A | Performance B / Sequencer A | Sequencer B |
| --- | --- | --- | --- |
| 1 | Kick hit | Kick loop | Alternate kick loop |
| 2 | Snare hit | Snare loop | Alternate hat loop |
| 3 | Closed hat hit | Hat loop | Alternate bass loop |
| 4 | Open hat hit | Bass loop | Alternate section |
| 5 | Clap hit | Clap loop | Kick hit |
| 6 | Rim hit | Drum section | Snare hit |
| 7 | Percussion hit | Full section | Bass hit |
| 8 | Tom hit | Stop preset playback | Stop preset playback |

Loop and section pads toggle on and off. Starts land on the next beat. Switching presets stops the current preset's playback.

## Map your own sounds and sequences

After loading the controller script, customize the active mapping using MIDI note numbers. This example maps Bank A Pad 1 to acoustic guitar and Bank B Pad 1 to the `~verse` section from the quick start.

```supercollider
(
var guitar = ~guitar[\acoustic];
var verse = ~verse;

~miniLab3[\pads][36] = { |velocity|
    guitar.play((amp: 0.18 * velocity / 127));
};
~miniLab3[\pads][44] = {
    if (verse.playing) { verse.stop } { verse.play(quant: 1) };
};
~miniLab3[\presets][\mySet] = ~miniLab3[\pads].copy;
)

~miniLab3.selectPreset(\mySet);
```

Use a `Sequence` in place of `verse` to toggle a single track. Put custom assignments in your setup script to restore them after restarting SuperCollider. The preset's stop pads stop its supplied sounds and sequences. To include your own section, assign a stop pad to `{ ~miniLab3.stopPlayback; ~verse.stop }`.

To bind another knob, give it an unused absolute CC in MIDI Control Center and add a callback such as `~miniLab3[\controls][26] = { |value| ~kick.setStepBeats(value.linexp(0, 127, 0.125, 0.5)) };`, using `~kick` from the quick start.
