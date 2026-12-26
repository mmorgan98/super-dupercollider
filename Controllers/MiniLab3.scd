(
var controller, drumNames, drums, drumAmps, tone, tracks, alternate, scenes, rates;
var hit, trigger, stop, layout, setTone, setLevel, responders = [];

if (~drum.isNil or: { Sequence.patternNames.isEmpty }) {
    "Evaluate Framework/Base.scd before loading MiniLab3.scd.".warn;
} {
    if (~miniLab3.notNil) { ~miniLab3.disconnect };

    drumNames = [\kick, \snare, \hat, \openHat, \clap, \rim, \perc, \tom];
    drums = drumNames.collect { |name|
        var instrument = ~drum[name];
        Sound.new("minilab3_" ++ name, instrument.graph, instrument.defaults);
    };
    drumAmps = drums.collect { |instrument| instrument.defaultAmplitude * 0.55 };
    tone = Sound.new(\minilab3_tone, { |freq=110, cutoff=1800, amp=0.14, pan=0|
        var envelope = EnvGen.kr(Env.perc(0.004, 0.22), doneAction: 2);
        var signal = LPF.ar((Saw.ar(freq) + SinOsc.ar(freq * 0.5)) * 0.35, cutoff);
        Pan2.ar(signal * envelope * amp, pan);
    }, (freq: 110, cutoff: 1800, amp: 0.14));

    tracks = [
        Sequence.make(\minilab3_kick, drums[0], \fourOnFloor),
        Sequence.make(\minilab3_snare, drums[1], \backbeat),
        Sequence.make(\minilab3_hat, drums[2], \trapHats),
        Sequence.make(\minilab3_bass, tone, \tresillo),
        Sequence.make(\minilab3_clap, drums[4], \offbeat)
    ];
    alternate = [
        Sequence.make(\minilab3_kickAlt, drums[0], \halfTime),
        Sequence.make(\minilab3_hatAlt, drums[2], \shuffle16),
        Sequence.make(\minilab3_bassAlt, tone, \dotted8)
    ];
    scenes = [
        Section.new(\minilab3_drums, tracks.keep(3)),
        Section.new(\minilab3_full, tracks),
        Section.new(\minilab3_alternate, alternate)
    ];
    rates = (tracks ++ alternate).collect { |track| [track, track.stepBeats] };

    hit = { |instrument|
        { |velocity| instrument.play((amp: instrument.defaultAmplitude * (velocity / 127))) };
    };
    trigger = { |track|
        { if (track.playing) { track.stop } { track.play(quant: 1) } };
    };
    stop = {
        (tracks ++ alternate).do { |track| track.stop };
        (drums ++ [tone]).do { |instrument| instrument.stop };
    };
    layout = { |bankA, bankB|
        var pads = Dictionary.new;
        (bankA ++ bankB).do { |action, index| pads[36 + index] = action };
        pads;
    };
    setTone = { |key, value|
        tone.setDefaults(tone.defaults.copy.put(key, value));
        tone.activeNodes.do { |voice| if (voice.isPlaying) { voice.set(key, value) } };
    };
    setLevel = { |level|
        drums.do { |instrument, index|
            instrument.setDefaults(instrument.defaults.copy.put(\amp, drumAmps[index] * level));
        };
        setTone.value(\amp, 0.14 * level);
    };

    controller = (
        tracks: (tracks ++ alternate),
        tone: tone,
        presets: (
            performance: layout.value(
                drums.collect(hit),
                tracks.collect(trigger) ++ [trigger.value(scenes[0]), trigger.value(scenes[1]), stop]
            ),
            sequencer: layout.value(
                tracks.collect(trigger) ++ [trigger.value(scenes[0]), trigger.value(scenes[1]), stop],
                alternate.collect(trigger) ++ [
                    trigger.value(scenes[2]), hit.value(drums[0]), hit.value(drums[1]), hit.value(tone), stop
                ]
            )
        ),
        controls: Dictionary[
            21 -> { |value| Sequence.setBpm(value.linlin(0, 127, 60, 180)) },
            22 -> { |value|
                var factor = value.linexp(0, 127, 0.5, 2);
                rates.do { |entry| entry[0].setStepBeats(entry[1] / factor) };
            },
            23 -> { |value| setTone.value(\freq, value.linexp(0, 127, 55, 880)) },
            24 -> { |value| setTone.value(\cutoff, value.linexp(0, 127, 250, 9000)) },
            25 -> { |value| setLevel.value(value / 127) }
        ],
        selectPreset: { |self, name = \performance|
            var mapping = self[\presets][name];
            if (mapping.isNil) {
                ("[MiniLab 3] Unknown preset " ++ name).warn;
            } {
                stop.value;
                self[\pads] = mapping.copy;
                ("[MiniLab 3] Preset " ++ name).postln;
            };
            self;
        },
        pad: { |self, note, velocity = 100|
            if (velocity > 0) { self[\pads][note].value(velocity) };
        },
        control: { |self, number, value|
            self[\controls][number].value(value.clip(0, 127));
        },
        key: { |self, note, velocity|
            if (velocity > 0) {
                tone.play((freq: note.midicps, amp: tone.defaultAmplitude * (velocity / 127)));
            };
        },
        stopPlayback: { stop.value },
        disconnect: {
            responders.do { |handler| handler.free };
            responders = [];
            stop.value;
        },
        connect: { |self, sourceIndex, padChannel = 10, controlChannel = 1, keyChannel = 1|
            var endpoint, candidates;
            if (MIDIClient.initialized.not) { MIDIClient.init } { MIDIClient.list };
            if (sourceIndex.notNil) {
                endpoint = MIDIClient.sources[sourceIndex];
            } {
                candidates = MIDIClient.sources.select { |port|
                    var label = (port.device ++ " " ++ port.name).toLower.replace(" ", "");
                    label.contains("minilab3") and: {
                        ["daw", "alv", "mcu", "hui", "din", "midiin2", "midiin3", "midiin4"]
                        .any { |suffix| label.contains(suffix) }.not
                    };
                };
                if (candidates.size == 1) { endpoint = candidates.first };
            };
            if (endpoint.isNil) {
                MIDIClient.sources.do { |port, index| [index, port].postln };
                "[MiniLab 3] Choose the USB MIDI input by running ~miniLab3.connect(index).".warn;
            } {
                self.disconnect;
                MIDIIn.connect(MIDIClient.sources.indexOf(endpoint), endpoint);
                responders = [
                    MIDIFunc.noteOn({ |vel, note| self.pad(note, vel) },
                        chan: padChannel - 1, srcID: endpoint.uid),
                    MIDIFunc.noteOn({ |vel, note| self.key(note, vel) },
                        chan: keyChannel - 1, srcID: endpoint.uid),
                    MIDIFunc.cc({ |val, cc| self.control(cc, val) },
                        chan: controlChannel - 1, srcID: endpoint.uid)
                ];
                responders.do { |handler| handler.permanent_(true) };
                ("[MiniLab 3] Listening to " ++ endpoint.name).postln;
            };
            self;
        }
    );

    ~miniLab3 = controller;
    controller.selectPreset;
    setLevel.value(1);
};
)
