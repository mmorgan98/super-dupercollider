# Super Duper Collider

A SuperCollider framework for triggering sounds, sequencing steps, and playing layers together as sections.

## Quick start

1. Add this checkout's `Framework/Classes` directory to the SuperCollider class library include paths and recompile the class library. If you previously copied these classes into Extensions, remove the old copies or update them in place.
2. Open `Framework/Base.scd` and evaluate the whole file to load the bundled sounds and patterns.
3. Evaluate `s.boot;` and wait for the server to report that it is ready. Then evaluate this block.

```supercollider
(
Sequence.setBpm(120);
~kick = Sequence.make(\demoKick, ~drum[\kick], \fourOnFloor, (amp: 0.35));
~hat = Sequence.make(\demoHat, ~drum[\hat], \trapHats, (amp: 0.12));
~verse = Section.new(\verse, [~kick, ~hat]);
~verse.play(quant: 4);
)
```

Evaluate `~verse.stop;` to stop both layers. Use `Sequence.patternNames` to browse available patterns. You can also play an instrument directly with `~bass[\mono].play((cutoff: 800));`.

## MIDI control

The [MiniLab 3 setup guide](Controllers/README.md) includes two ready-to-use SuperCollider mappings for drums, sequences, and sections. It also lists the matching MIDI Control Center assignments and shows how to map your own sounds.

## Playback

- Sections prepare their instruments before choosing a shared start beat. `quant: 4` starts on a four-beat grid and `quant: 0` starts as soon as the instruments are ready.
- Removing a playing layer stops that layer. A layer added during playback starts the next time you play the section. If two sections share the same Sequence object, the latest play takes ownership of that sequence. Use separate sequences that reference the same Sound for independent layers.
- `seekBeat(2)` seeks by beats and `seekStep(2)` seeks to zero-based step 2. During playback the next step uses the new position. Use `seekBeat` to align tracks with different step lengths.
- Zero and negative steps are rests. Positive numeric steps scale amplitude. Event steps can specify controls such as `(amp: 0.2, cutoff: 800)`. Event controls override playback overrides, which override sequence parameters and instrument defaults.
- Re-evaluating the library creates new sound objects. Recreate sequences that should use the reloaded definitions.

## Smoke tests

For a headless check, include `Framework/Classes` and `Tests/Classes` in the sclang library configuration. Run `sclang -D -l /path/to/sclang_conf.yaml Tests/Smoke.scd` from the repository root. `Tests/ServerSmoke.scd` exercises voice ownership on a separate local server on UDP port 57139 and requires an available audio output device. Its synth produces silence.
