(
var project = thisProcess.nowExecutingPath.dirname.dirname;
var check = { |condition, message| if (condition.not) { Error(message).throw } };
var initialStepBeats, recorded = List.new, controller;
try {
    (project +/+ "Framework/Base.scd").load;
    (project +/+ "Controllers/MiniLab3.scd").load;
    controller = ~miniLab3;
    controller[\tone].buildDefinition.asBytes;
    check.value(controller[\pads].size == 16, "Performance preset must map both banks");
    check.value(controller[\pads][36] === controller[\presets][\performance][36],
        "Performance should be the default preset");
    controller.selectPreset(\sequencer);
    check.value(controller[\pads].size == 16, "Sequencer preset must map both banks");
    check.value(controller[\pads][36] === controller[\presets][\sequencer][36],
        "Selecting the sequencer preset must change the pad map");

    controller[\pads][36] = { |velocity| recorded.add(velocity) };
    controller.pad(36, 0);
    controller.pad(36, 90);
    check.value(recorded.asArray == [90], "Pad dispatch must honor velocity and ignore note-off");
    controller.selectPreset(\performance);
    check.value(controller[\pads][36] === controller[\presets][\performance][36],
        "Changing the live mapping must leave the preset intact");

    initialStepBeats = controller[\tracks][0].stepBeats;
    controller.control(21, 127);
    controller.control(22, 127);
    controller.control(23, 0);
    controller.control(24, 127);
    controller.control(25, 0);
    check.value(Sequence.bpm == 180, "Tempo CC failed");
    check.value(controller[\tracks][0].stepBeats == (initialStepBeats / 2), "Rate CC failed");
    check.value(controller[\tone].defaults[\freq] == 55, "Frequency CC failed");
    check.value(controller[\tone].defaults[\cutoff] == 9000, "Cutoff CC failed");
    check.value(controller[\tone].defaults[\amp] == 0, "Level CC failed");
    controller.setControlLayout([31, 32], [1, 3], [controller[\tracks][0].name, ~bass[\mono].name]);
    controller.control(31, 0);
    controller.control(32, 0);
    check.value(controller[\tracks][0].stepBeats == (initialStepBeats * 2),
        "Scoped rate did not use the sequence's original step size");
    check.value(~bass[\mono].defaults[\cutoff] == 250, "Scoped cutoff did not update the selected sound");
    controller.disconnect;
    "MiniLab 3 mapping smoke tests passed".postln;
    0.exit;
} { |error|
    error.reportError;
    1.exit;
};
)
