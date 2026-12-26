(
var project = thisProcess.nowExecutingPath.dirname.dirname;
var check = { |condition, message| if (condition.not) { Error(message).throw } };

Routine({
    var first = SDCRecordingSound.new;
    var second = SDCRecordingSound.new;
    var a, b, section, controls;
    var waitForHit = { |instrument|
        40.do { if (instrument.events.isEmpty) { 0.025.wait } };
        check.value(instrument.events.notEmpty, "No step was played");
    };

    try {
        (project +/+ "Framework/Base.scd").load;
        check.value(Sequence.patternNames.includes(\fourOnFloor), "The bundled library did not load");
        Sound.registry.values.do { |sound| sound.buildDefinition.asBytes };
        controls = ~drum[\clap].buildDefinition.asSynthDesc.controlDict;
        check.value((controls[\amp].defaultValue - 0.55).abs < 0.0001,
            "Clap must expose the graph's amplitude");
        controls = ~bass[\mono].buildDefinition.asSynthDesc.controlDict;
        check.value(controls[\cutoff].notNil, "Bass cutoff must be exposed");
        // Let the clock catch up after compiling the bundled graphs.
        (Main.elapsedTime - thisThread.seconds + 0.05).max(0.05).wait;

        Sequence.setBpm(60);
        a = Sequence.new(\testA, first, [1, 0.5, 0, (amp: 0.25)], 0.125, (amp: 0.8), false);
        a.play((amp: 0.4), 0);
        waitForHit.value(first);
        a.seekStep(2);
        0.42.wait;
        check.value(first.events.collect { |e| e[\params][\amp] }.asArray == [0.4, 0.25],
            "Live seek, rests, or step amplitude precedence failed");
        check.value((a.playing == false) and: { a.status == \stopped }, "One-shot status is stale");

        first.events.clear;
        a.setSteps([1]).setLoop(true);
        b = Sequence.new(\testB, second, [1], 0.125);
        section = Section.new(\testSection, "testA").add(b);
        check.value(section.sequenceNames.asArray == [\testA, \testB], "Section name lookup failed");
        section.play(nil, 0);
        waitForHit.value(second);
        check.value(first.events.first[\beat] == second.events.first[\beat], "Layers started on different beats");
        section.remove(\testA);
        check.value(a.playing.not and: { b.playing }, "Removing a layer should stop only that layer");
        section.clear;
        check.value(b.playing.not and: { section.status == \stopped }, "Clearing a section must stop its layers");

        "Playback smoke tests passed".postln;
        0.exit;
    } { |error|
        error.reportError;
        1.exit;
    };
}).play(SystemClock);
)
