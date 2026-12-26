(
var server = Server(\sdcSmoke, NetAddr("127.0.0.1", 57139));
var check = { |condition, message| if (condition.not) { Error(message).throw } };
Server.default = server;
server.options.numInputBusChannels = 0;
server.options.numOutputBusChannels = 2;
server.latency = 0.05;

server.waitForBoot({
    var silent, a, b, section, firstVoices, liveVoices;
    try {
        silent = Sound.new(\silentTest, { |freq=440, amp=0.2, hold=1|
            var env = EnvGen.kr(Env.linen(0.001, hold, 0.001), doneAction: 2);
            Silent.ar(2) * env;
        });
        a = Sequence.new(\silentA, silent, [1], 1, loop: true);
        b = Sequence.new(\silentB, silent, [1], 1, loop: true);
        section = Section.new(\serverSection, [a, b]);
        section.play(nil, 0);
        100.do {
            if (silent.activeNodes.count { |voice| voice.isPlaying } < 2) { 0.025.wait };
        };
        firstVoices = silent.activeNodes.select { |voice| voice.isPlaying };
        check.value(firstVoices.size >= 2, "Shared sound did not spawn both layers");
        section.remove(a);
        0.16.wait;
        liveVoices = firstVoices.select { |voice| silent.activeNodes.includes(voice) };
        check.value(liveVoices.size == 1, "Removing a layer must leave only the other layer's voice");
        section.stop;
        0.18.wait;
        check.value(silent.activeNodes.isEmpty, "Stopping left voices running");
        server.quit;
        "Server playback smoke tests passed".postln;
        0.3.wait;
        0.exit;
    } { |error|
        error.reportError;
        server.quit;
        0.3.wait;
        1.exit;
    };
}, 10, { "Server playback smoke test could not boot".warn; 1.exit });
)
