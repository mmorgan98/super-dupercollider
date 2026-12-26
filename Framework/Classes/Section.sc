Section : BaseModule {
    classvar <registry;
    var <sequences;

    *initClass {
        registry = Dictionary.new;
    }

    *new { |name, sequences = nil|
        ^super.new(name, \Section).initSection(sequences);
    }

    *named { |name|
        ^registry.at(name.asString);
    }

    *play { |name, overrides = nil, quant = 1|
        var section = this.named(name);
        if (section.isNil) {
            ("[Section] Unknown section: " ++ name.asString).warn;
            ^nil;
        };
        ^section.play(overrides, quant);
    }

    *stop { |name|
        var section = this.named(name);
        if (section.notNil) { section.stop };
        ^section;
    }

    *stopAll {
        registry.values.do { |section| section.stop };
        ^this;
    }

    *allNames {
        ^registry.keys.collect { |k| k.asSymbol };
    }

    *setBpm { |newBpm = 140|
        ^Sequence.setBpm(newBpm);
    }

    *bpm {
        ^Sequence.bpm;
    }

    initSection { |inSequences|
        var previous = this.class.named(this.name);
        if (previous.notNil) { previous.free };
        sequences = List.new;
        this.addAll(inSequences);
        registry.put(this.name.asString, this);
        ^this;
    }

    resolveSequence { |item|
        var seq;
        if (item.isNil) { ^nil };
        if (item.isKindOf(Sequence)) { ^item };
        seq = Sequence.named(item);
        if (seq.isNil) {
            ("[Section] Unknown sequence for `" ++ this.name ++ "`: " ++ item.asString).warn;
        };
        ^seq;
    }

    add { |sequenceOrName|
        var seq = this.resolveSequence(sequenceOrName);
        if (seq.isNil) { ^this };
        if (sequences.detect({ |s| s === seq }).isNil) {
            sequences.add(seq);
        };
        ^this;
    }

    addAll { |items|
        if (items.isNil) { ^this };
        if (items.isKindOf(String) or: { items.isKindOf(SequenceableCollection).not }) {
            this.add(items);
            ^this;
        };
        items.do { |item| this.add(item) };
        ^this;
    }

    remove { |sequenceOrName|
        var seq = sequences.detect { |member|
            if (sequenceOrName.isKindOf(Sequence)) {
                member === sequenceOrName
            } {
                member.name == sequenceOrName.asString
            };
        };
        if (seq.notNil) {
            if (seq.owner === this) { seq.stop };
            sequences.remove(seq);
        };
        ^this;
    }

    clear {
        this.stop;
        sequences.clear;
        ^this;
    }

    sequenceNames {
        ^sequences.collect { |seq| seq.name.asSymbol };
    }

    play { |overrides = nil, quant = 1|
        if (sequences.isEmpty) {
            ("[Section] No sequences in `" ++ this.name ++ "`.").warn;
            ^this;
        };
        Sequence.startTogether(sequences, overrides, quant, this);
        ^this;
    }

    stop {
        sequences.do { |seq|
            if (seq.owner === this) { seq.stop };
        };
        ^this;
    }

    playing {
        ^sequences.any { |seq| (seq.owner === this) and: { seq.playing } };
    }

    state { ^if (this.playing) { \playing } { \stopped } }
    status { ^this.state }

    seek { |beatOrStep = 0|
        sequences.do { |seq| seq.seek(beatOrStep) };
        position = beatOrStep;
        ^this;
    }

    seekBeat { |beat = 0|
        sequences.do { |seq| seq.seekBeat(beat) };
        position = beat;
        ^this;
    }

    seekStep { |step = 0|
        sequences.do { |seq| seq.seekStep(step) };
        position = step;
        ^this;
    }

    free {
        this.stop;
        if (this.class.named(this.name) === this) { registry.removeAt(this.name.asString) };
        ^this;
    }
}
