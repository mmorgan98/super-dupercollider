(
var controller, drumNames, drums, drumAmps, tone, tracks, alternate, scenes, rates;
var hit, stop, target, actionFor, layout, loopTargets, presetTargets, actions, setSound, setLevel;
var effectSpecs, trackRates = IdentityDictionary.new, soundLevels = IdentityDictionary.new;
var responders = [], presetLevel = 1;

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
    rates.do { |entry| trackRates[entry[0]] = entry[1] };
    drums.do { |instrument, index| soundLevels[instrument] = drumAmps[index] };
    soundLevels[tone] = 0.14;

    hit = { |instrument|
        { |velocity| instrument.play((amp: instrument.defaultAmplitude * (velocity / 127))) };
    };
    stop = {
        (tracks ++ alternate).do { |track| track.stop };
        (drums ++ [tone]).do { |instrument| instrument.stop };
    };
    target = { |kind, object| [kind, object.name] };
    actionFor = { |assignment|
        var kind = assignment[0];
        var name = assignment[1];
        switch(kind,
            \sound, { { |velocity|
                var instrument = Sound.named(name);
                if (instrument.notNil) { hit.value(instrument).value(velocity) };
            } },
            \sequence, { {
                var track = Sequence.named(name);
                if (track.notNil) { if (track.playing) { track.stop } { track.play(quant: 1) } };
            } },
            \section, { {
                var section = Section.named(name);
                if (section.notNil) { if (section.playing) { section.stop } { section.play(quant: 1) } };
            } },
            \stop, { stop },
            { nil }
        );
    };
    layout = { |numbers, targets|
        var pads = Dictionary.new;
        targets.do { |assignment, index| pads[numbers[index]] = actionFor.value(assignment) };
        pads;
    };
    loopTargets = tracks.collect { |track| target.value(\sequence, track) }
        ++ scenes.keep(2).collect { |scene| target.value(\section, scene) } ++ [[\stop, ""]];
    presetTargets = (
        performance: drums.collect { |instrument| target.value(\sound, instrument) } ++ loopTargets,
        sequencer: loopTargets ++ alternate.collect { |track| target.value(\sequence, track) }
            ++ [target.value(\section, scenes[2]), target.value(\sound, drums[0]),
                target.value(\sound, drums[1]), target.value(\sound, tone), [\stop, ""]]
    );
    setSound = { |instrument, key, value|
        instrument.setDefaults(instrument.defaults.copy.put(key, value));
        instrument.activeNodes.do { |voice| if (voice.isPlaying) { voice.set(key, value) } };
    };
    setLevel = { |level|
        presetLevel = level;
        drums.do { |instrument, index|
            instrument.setDefaults(instrument.defaults.copy.put(\amp, drumAmps[index] * level));
        };
        setSound.value(tone, \amp, 0.14 * level);
    };

    effectSpecs = [
        [60, 180, false, " BPM"], [0.5, 2, true, "x"], [55, 880, true, " Hz"],
        [250, 9000, true, " Hz"], [0, 1, false, ""]
    ];
    actions = [
            { |value| Sequence.setBpm(value) },
            { |value, name|
                var track, base;
                if (name.isEmpty) {
                    rates.do { |entry| entry[0].setStepBeats(entry[1] / value) };
                } {
                    track = Sequence.named(name);
                    if (track.notNil) {
                        base = trackRates[track] ? track.stepBeats;
                        trackRates[track] = base;
                        track.setStepBeats(base / value);
                    };
                };
            },
            { |value, name|
                var instrument = if (name.isEmpty) { tone } { Sound.named(name) };
                if (instrument.notNil) { setSound.value(instrument, \freq, value) };
            },
            { |value, name|
                var instrument = if (name.isEmpty) { tone } { Sound.named(name) };
                if (instrument.notNil) { setSound.value(instrument, \cutoff, value) };
            },
            { |value, name|
                var instrument, base;
                if (name.isEmpty) { setLevel.value(value) } {
                    instrument = Sound.named(name);
                    if (instrument.notNil) {
                        base = soundLevels[instrument] ? instrument.defaultAmplitude;
                        soundLevels[instrument] = base;
                        setSound.value(instrument, \amp, base * value);
                    };
                };
            }
    ];
    controller = (
        tracks: (tracks ++ alternate),
        tone: tone,
        effectSpecs: effectSpecs,
        scaleControl: { |self, choice, value|
            var spec = effectSpecs[choice];
            if (spec[2]) { value.linexp(0, 127, spec[0], spec[1]) } {
                value.linlin(0, 127, spec[0], spec[1])
            };
        },
        readControl: { |self, choice, name|
            var track, instrument, value, spec = effectSpecs[choice];
            var reading = switch(choice,
                0, { Sequence.bpm },
                1, {
                    track = if (name.isEmpty) { tracks.first } { Sequence.named(name) };
                    if (track.notNil) { (trackRates[track] ? track.stepBeats) / track.stepBeats };
                },
                2, {
                    instrument = if (name.isEmpty) { tone } { Sound.named(name) };
                    instrument !? { instrument.defaults[\freq] };
                },
                3, {
                    instrument = if (name.isEmpty) { tone } { Sound.named(name) };
                    instrument !? { instrument.defaults[\cutoff] };
                },
                4, {
                    if (name.isEmpty) { presetLevel } {
                        instrument = Sound.named(name);
                        instrument !? {
                            value = instrument.defaultAmplitude;
                            value / (soundLevels[instrument] ? value).max(0.00001);
                        };
                    };
                }
            ) ? spec[0];
            if (spec[2]) { reading.explin(spec[0], spec[1], 0, 127) } {
                reading.linlin(spec[0], spec[1], 0, 127)
            };
        },
        presetTargets: presetTargets,
        presets: presetTargets.collect { |targets| layout.value((36..51), targets) },
        setPadLayout: { |self, numbers, targets|
            self[\pads] = layout.value(numbers, targets);
        },
        setControlLayout: { |self, numbers, choices, names|
            var controls = Dictionary.new;
            numbers.do { |cc, index|
                var choice = choices[index];
                var name = if (names.isNil) { "" } { names[index] };
                controls[cc] = { |value|
                    actions[choice].value(self.scaleControl(choice, value), name);
                };
            };
            self[\controls] = controls;
        },
        selectPreset: { |self, name = \performance|
            var mapping = self[\presets][name];
            if (mapping.isNil) {
                ("[MiniLab 3] Unknown preset " ++ name).warn;
            } {
                stop.value;
                self[\pads] = mapping.copy;
                self[\presetName] = name;
                self[\uiMap] = nil;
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
        receivePad: { |self, note, velocity|
            if (velocity > 0 and: { self[\onPad].value(note, velocity) != true }) {
                self.pad(note, velocity);
            };
        },
        receiveControl: { |self, number, value|
            if (self[\onControl].value(number, value) != true) { self.control(number, value) };
        },
        key: { |self, note, velocity|
            if (velocity > 0) {
                tone.play((freq: note.midicps, amp: tone.defaultAmplitude * (velocity / 127)));
            };
        },
        stopPlayback: { stop.value },
        disconnect: { |self|
            responders.do { |handler| handler.free };
            responders = [];
            self[\source] = nil;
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
                    MIDIFunc.noteOn({ |vel, note| self.receivePad(note, vel) },
                        chan: padChannel - 1, srcID: endpoint.uid),
                    MIDIFunc.noteOn({ |vel, note| self.key(note, vel) },
                        chan: keyChannel - 1, srcID: endpoint.uid),
                    MIDIFunc.cc({ |val, cc| self.receiveControl(cc, val) },
                        chan: controlChannel - 1, srcID: endpoint.uid)
                ];
                responders.do { |handler| handler.permanent_(true) };
                self[\source] = endpoint;
                ("[MiniLab 3] Listening to " ++ endpoint.name).postln;
            };
            self;
        }
    );

    ~miniLab3 = controller;
    controller.selectPreset;
    controller.setControlLayout((21..25), (0..4));
    setLevel.value(1);
};
)
