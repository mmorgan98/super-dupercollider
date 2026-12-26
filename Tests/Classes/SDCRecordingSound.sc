SDCRecordingSound {
    var <events;

    *new { ^super.new.init }

    init {
        events = List.new;
        ^this;
    }

    play { |params|
        events.add((params: params.copy, beat: thisThread.beats));
    }
}
