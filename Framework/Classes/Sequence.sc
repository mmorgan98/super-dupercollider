Sequence : BaseModule {
    classvar <registry, <bpm, <clock, <patterns, <patternStepBeats;
    var <sound, <steps, <stepBeats, <baseParams, <loop, <cursor, <player, <playing;
    var <owner, runToken, voiceGroup;

    *initClass {
        registry = Dictionary.new;
        bpm = 140;
        clock = nil;
        patterns = Dictionary.new;
        patternStepBeats = Dictionary.new;
        CmdPeriod.add({ this.stopAll });
        ServerQuit.add({ |server| if (server === Server.default) { this.stopAll } });
    }

    *ensureClock {
        if (clock.isNil) {
            clock = TempoClock.new((bpm ? 140) / 60);
        };
        ^clock;
    }

    *setBpm { |newBpm = 140|
        bpm = newBpm.asFloat.max(1);
        this.ensureClock.tempo = bpm / 60;
        ^bpm;
    }

    *beat {
        ^this.ensureClock.beats;
    }

    *stopClock {
        this.stopAll;
        if (clock.notNil) { clock.clear };
        ^clock;
    }

    *new { |name, sound, steps = nil, stepBeats = 0.25, baseParams = nil, loop = true|
        ^super.new(name, \Sequence).initSequence(sound, steps, stepBeats, baseParams, loop);
    }

    *named { |name|
        ^registry.at(name.asString);
    }

    *play { |name, overrides = nil, quant = 1|
        var seq = this.named(name);
        if (seq.isNil) {
            ("[Sequence] Unknown sequence: " ++ name.asString).warn;
            ^nil;
        };
        ^seq.play(overrides, quant);
    }

    *stop { |name|
        var seq = this.named(name);
        if (seq.notNil) { seq.stop };
        ^seq;
    }

    *stopAll {
        registry.values.do { |seq| seq.stop };
        ^this;
    }

    *startTogether { |tracks, overrides, quant = 1, owner|
        var useClock = this.ensureClock;
        var runs = List.new;
        var sounds = IdentitySet.new;
        var remaining, failed = false, start;

        tracks.do { |seq|
            var token = seq.prepareRun(owner);
            if (token.notNil) {
                runs.add([seq, token]);
                if (seq.sound.isKindOf(Sound)) { sounds.add(seq.sound) };
            };
        };
        start = {
            var referenceBeat = useClock.elapsedBeats.max(useClock.beats);
            var beat = (quant ? 0).asQuant.nextTimeOnGrid(useClock, referenceBeat);
            runs.do { |run|
                if (failed) { run[0].cancelRun(run[1]) } {
                    run[0].queueRun(run[1], useClock, beat, overrides)
                };
            };
        };
        remaining = sounds.size;
        if (remaining == 0) { start.value } {
            sounds.do { |instrument|
                instrument.prepare({ |ready|
                    failed = failed or: { ready.not };
                    remaining = remaining - 1;
                    if (remaining == 0) { start.value };
                });
            };
        };
    }

    *allNames {
        ^registry.keys.collect { |k| k.asSymbol };
    }

    *registerPattern { |name, steps, stepBeats = 0.25|
        patterns[name.asSymbol] = (steps ? [1, 0, 0, 0]).copy;
        patternStepBeats[name.asSymbol] = stepBeats.max(0.001);
        ^name.asSymbol;
    }

    *patternNames {
        ^patterns.keys.asArray.collect { |k| k.asSymbol }.sort({ |a, b| a.asString <= b.asString });
    }

    *make { |sequenceName, sound, patternName = \fourOnFloor, baseParams = nil, loop = true, bpm = nil|
        var usePattern = patternName;
        var useParams = baseParams;
        var useLoop = loop;
        var useBpm = bpm;
        var pattern;
        var stepBeats;

        // Friendly fallback for calls like:
        // Sequence.make(\name, sound, (amp: 0.3), true, 140)
        if (patternName.isKindOf(Dictionary)) {
            usePattern = \fourOnFloor;
            useParams = patternName;
            if (((baseParams == true) or: { baseParams == false }) and: { loop.isNumber and: { bpm.isNil } }) {
                useLoop = baseParams;
                useBpm = loop;
            };
        };

        if (usePattern.isKindOf(String)) { usePattern = usePattern.asSymbol };
        pattern = patterns[usePattern.asSymbol];
        stepBeats = patternStepBeats[usePattern.asSymbol] ? 0.25;
        if (pattern.isNil) {
            ("[Sequence] Unknown pattern: " ++ usePattern.asString).warn;
            ^nil;
        };
        if (useBpm.notNil) { this.setBpm(useBpm) };
        ^this.new(sequenceName, sound, pattern, stepBeats, useParams, useLoop);
    }

    initSequence { |inSound, inSteps, inStepBeats, inBaseParams, inLoop|
        var previous;
        if (inSound.isNil or: { inSound.respondsTo(\play).not }) {
            ("[Sequence] Invalid sound for `" ++ this.name ++ "`.").warn;
            ^nil;
        };

        previous = this.class.named(this.name);
        if (previous.notNil) { previous.free };
        sound = inSound;
        steps = (inSteps ? [1, 0, 0, 0]).copy;
        stepBeats = inStepBeats.max(0.001);
        baseParams = (inBaseParams ? ()).copy;
        loop = inLoop;
        cursor = 0;
        player = nil;
        playing = false;
        registry.put(this.name.asString, this);
        ^this;
    }

    eventForStep { |step|
        if (step.isKindOf(Dictionary)) { ^step };
        if (step.isNumber) {
            if (step <= 0) { ^nil };
            ^(amp: step.asFloat);
        };
        if (step == true) { ^() };
        ^nil;
    }

    play { |overrides = nil, quant = 1|
        this.class.startTogether([this], overrides, quant);
        ^this;
    }

    prepareRun { |inOwner|
        this.stop;
        if (steps.isEmpty) { ^nil };
        if (sound.isKindOf(Sound) and: { Server.default.serverRunning.not }) {
            "[Sequence] Server is not running. Boot with s.boot.".warn;
            ^nil;
        };
        cursor = cursor.clip(0, steps.size - 1);
        owner = inOwner;
        runToken = Object.new;
        playing = true;
        state = \playing;
        ^runToken;
    }

    cancelRun { |token|
        if (runToken === token) { this.stop };
    }

    queueRun { |token, useClock, beat, overrides|
        var sharedParams = baseParams.copy;
        if (runToken !== token) { ^this };
        if (overrides.isKindOf(Dictionary)) { sharedParams.putAll(overrides) };
        player = Routine({
            while { (runToken === token) and: { cursor < steps.size } } {
                var step = steps[cursor];
                var event = this.eventForStep(step);

                position = cursor;
                if (event.notNil) {
                    this.playStep(step, event, sharedParams);
                };

                cursor = cursor + 1;
                if (loop and: { cursor >= steps.size }) {
                    cursor = 0;
                };
                stepBeats.wait;
            };

            if (runToken === token) {
                playing = false;
                state = \stopped;
                player = nil;
                cursor = 0;
            };
        });
        useClock.schedAbs(beat, player);
        ^this;
    }

    playStep { |step, event, sharedParams|
        var params = sharedParams.copy;
        var isInstrument = sound.isKindOf(Sound);
        var amp;
        if (step.isNumber) {
            amp = params[\amp] ?? { if (isInstrument) { sound.defaultAmplitude } };
            params[\amp] = (amp ? 1) * step;
        } {
            params.putAll(event);
        };
        if (isInstrument) {
            if (voiceGroup.isNil or: { voiceGroup.isPlaying.not }) {
                voiceGroup = Group.head(Server.default.defaultGroup).register(true);
            };
            sound.play(params, voiceGroup, voiceGroup.server.latency);
        } {
            sound.play(params);
        };
    }

    stop {
        var group = voiceGroup;
        runToken = nil;
        owner = nil;
        playing = false;
        if (player.notNil) {
            player.stop;
            player = nil;
        };
        voiceGroup = nil;
        if (group.notNil and: { group.isPlaying } and: { group.server.serverRunning }) {
            var delay = group.server.latency + (Main.elapsedTime - thisThread.seconds).max(0);
            // Mute immediately and let already timestamped hits reach the group before freeing it.
            group.run(false);
            SystemClock.sched(delay, {
                if (group.isPlaying and: { group.server.serverRunning }) { group.free };
                nil;
            });
        };
        if (sound.notNil and: { sound.isKindOf(Sound).not } and: { sound.respondsTo(\stop) }) {
            sound.stop;
        };
        state = \stopped;
        ^this;
    }

    seek { |beatOrStep = 0|
        if (beatOrStep.isNumber and: { beatOrStep.frac == 0 }) {
            ^this.seekStep(beatOrStep)
        };
        ^this.seekBeat(beatOrStep);
    }

    seekBeat { |beat = 0|
        ^this.seekStep((beat / stepBeats).floor);
    }

    seekStep { |step = 0|
        cursor = step.asInteger.clip(0, steps.size.max(1) - 1);
        position = cursor;
        ^this;
    }

    setSteps { |newSteps|
        steps = (newSteps ? [1, 0, 0, 0]).copy;
        cursor = 0;
        ^this;
    }

    setStepBeats { |newStepBeats = 0.25|
        stepBeats = newStepBeats.max(0.001);
        ^this;
    }

    setLoop { |enabled = true|
        loop = enabled;
        ^this;
    }

    free {
        this.stop;
        if (this.class.named(this.name) === this) { registry.removeAt(this.name.asString) };
        ^this;
    }
}
