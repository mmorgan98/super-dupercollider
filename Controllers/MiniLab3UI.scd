(
var controller = ~miniLab3;
var window, padsPanel, knobsPanel, status, input, preset, bank, mode, targetKind, targetName;
var pads, knobs, knobNames, noteLabel, selected = 0, learning, padHook, ccHook;
var scopeMenu, scopeLabel, scopeNames, currentKnob = 0;
var padNumbers, targets, ccNumbers, ccChoices, ccScopes, targetNames, inputPorts = [];
var background = Color.fromHexString("#101820"), panel = Color.fromHexString("#1A2630");
var tile = Color.fromHexString("#263844"), accent = Color.fromHexString("#70E1BC");
var ink = Color.fromHexString("#EAF1F6"), muted = Color.fromHexString("#A8BAC8");
var kinds = [\none, \sound, \sequence, \section, \stop];
var effects = ["Tempo", "Step rate", "Tone frequency", "Tone cutoff", "Level"];
var label, button, redraw, listTargets, listScopes, showValue, syncKnobs, apply, reset, chooseBank;
var swapNumber, stopMapped;
var saveMap, loadMap;

if (controller.isNil) {
    "Evaluate Framework/Base.scd and Controllers/MiniLab3.scd first.".warn;
} {
    if (~miniLab3Window.notNil) { ~miniLab3Window.close };

    label = { |parent, bounds, title, size = 12, color|
        StaticText(parent, bounds).string_(title).stringColor_(color ? ink)
            .font_(Font("Segoe UI", size));
    };
    button = { |parent, bounds, title, action|
        Button(parent, bounds).states_([[title, ink, tile]]).action_(action);
    };
    stopMapped = {
        controller.stopPlayback;
        targets.do { |assignment|
            var name = assignment[1];
            switch(assignment[0],
                \sound, { Sound.named(name) !? _.stop },
                \sequence, { Sequence.named(name) !? _.stop },
                \section, { Section.named(name) !? _.stop }
            );
        };
    };
    apply = {
        controller.setPadLayout(padNumbers, targets);
        controller.setControlLayout(ccNumbers, ccChoices, ccScopes);
        controller[\uiMap] = [padNumbers, targets, ccNumbers, ccChoices, ccScopes];
    };
    reset = { |name|
        if (targets.notNil) { stopMapped.value };
        padNumbers = (36..51);
        targets = controller[\presetTargets][name].collect(_.copy);
        ccNumbers = (21..25);
        ccChoices = (0..4);
        ccScopes = "" ! 5;
        learning = nil;
        apply.value;
    };
    swapNumber = { |numbers, index, number|
        var previous = numbers.indexOf(number);
        if (previous.notNil) { numbers[previous] = numbers[index] };
        numbers[index] = number;
        apply.value;
    };
    listTargets = {
        var kind = kinds[targetKind.value];
        var saved = targets[selected];
        targetNames = switch(kind,
            \sound, { Sound.registry.keys.asArray.sort },
            \sequence, { Sequence.registry.keys.asArray.sort },
            \section, { Section.registry.keys.asArray.sort },
            { [] }
        );
        targetNames = targetNames.reject { |name| name.includes(Char.nl) or: { name.includes(13.asAscii) } };
        if ((saved[0] == kind) and: { saved[1].notEmpty } and: {
            targetNames.any { |name| name == saved[1] }.not
        }) {
            targetNames = targetNames.add(saved[1]);
        };
        targetName.items_(["Choose a target"] ++ targetNames);
        targetName.enabled_(targetNames.notEmpty);
        targetName.value_((targetNames.detectIndex { |name| name == saved[1] } ? -1) + 1);
    };
    listScopes = {
        var choice = ccChoices[currentKnob];
        var current = ccScopes[currentKnob];
        scopeLabel.string_("Target for CC " ++ ccNumbers[currentKnob]);
        scopeNames = switch(choice,
            0, { [] },
            1, { Sequence.registry.keys.asArray.sort },
            2, { Sound.registry.values.select { |sound|
                sound.graph.def.argNames.includes(\freq)
            }.collect(_.name).asArray.sort },
            3, { Sound.registry.values.select { |sound|
                sound.graph.def.argNames.includes(\cutoff)
            }.collect(_.name).asArray.sort },
            { Sound.registry.keys.asArray.sort }
        );
        scopeNames = scopeNames.reject { |name| name.includes(Char.nl) or: { name.includes(13.asAscii) } };
        if (current.notEmpty and: { scopeNames.any { |name| name == current }.not }) {
            scopeNames = scopeNames.add(current)
        };
        scopeMenu.items_([["Shared clock", "Preset sequences", "Preset tone", "Preset tone",
            "Preset instruments"][choice]] ++ scopeNames);
        scopeMenu.enabled_(scopeNames.notEmpty);
        scopeMenu.value_((scopeNames.detectIndex { |name| name == current } ? -1) + 1);
    };
    showValue = { |index, raw|
        var choice = ccChoices[index];
        var value = controller.scaleControl(choice, raw);
        var unit = controller[\effectSpecs][choice][3];
        var text = if (choice == 4) { (value * 100).round.asInteger.asString ++ "%" } {
            if (choice == 1) { value.round(0.01).asString } { value.round.asInteger.asString } ++ unit
        };
        knobs[index][2].string_(text);
    };
    syncKnobs = {
        knobs.do { |row, index|
            var raw = controller.readControl(ccChoices[index], ccScopes[index]);
            row[1].value_(raw / 127);
            showValue.value(index, raw);
        };
    };
    redraw = {
        var offset = bank.value * 8;
        var current = targets[selected];
        pads.do { |pad, index|
            var slot = index + offset;
            var assignment = targets[slot];
            var name = if (assignment[1].isEmpty) { assignment[0].asString } {
                assignment[1].replace("minilab3_", "")
            };
            pad.states_([[((index + 1).asString ++ "   /   Note " ++ padNumbers[slot] ++ "\n" ++ name.keep(18)),
                if (slot == selected) { background } { ink },
                if (slot == selected) { accent } { tile }]]);
        };
        noteLabel.string_("PAD " ++ ((selected % 8) + 1) ++ "   /   NOTE " ++ padNumbers[selected]);
        targetKind.value_(kinds.indexOf(current[0]) ? 0);
        listTargets.value;
        knobNames.do { |field, index| field.states_([["CC " ++ ccNumbers[index], ink, tile]]) };
        knobs.do { |row, index| row[0].value_(ccChoices[index]) };
        listScopes.value;
        syncKnobs.value;
    };
    chooseBank = { |index|
        selected = (selected % 8) + (index * 8);
        bank.value_(index);
        redraw.value;
    };

    saveMap = { |path|
        File.use(path, "w", { |file|
            file.write("SDC-MINILAB3-1\n");
            targets.do { |assignment, index|
                file.write([padNumbers[index], assignment[0], assignment[1]].join(Char.tab) ++ "\n");
            };
            ccNumbers.do { |number, index|
                file.write([number, ccChoices[index], ccScopes[index]].join(Char.tab) ++ "\n");
            };
        });
        status.string_("Saved " ++ PathName(path).fileName);
    };
    loadMap = { |path|
        var lines = File.readAllString(path).replace("\r", "").split(Char.nl);
        var newPads = List.new, newTargets = List.new, newCCs = List.new, newChoices = List.new;
        var newScopes = List.new;
        var integer = { |text, max|
            var number = text.asInteger;
            if ((text == number.asString) and: { number.inclusivelyBetween(0, max) }) { number };
        };
        var valid = lines[0] == "SDC-MINILAB3-1";
        if (lines.size < 22) { valid = false };
        if (valid) {
            16.do { |index|
                var fields = lines[index + 1].split(Char.tab);
                var number = integer.value(fields[0], 127);
                var kind = kinds.detect { |item| item.asString == fields[1] };
                valid = valid and: { fields.size >= 2 and: { number.notNil and: { kind.notNil } } };
                newPads.add(number);
                newTargets.add([kind, fields.drop(2).join(Char.tab)]);
            };
            5.do { |index|
                var fields = lines[index + 17].split(Char.tab);
                var number = integer.value(fields[0], 127);
                var choice = integer.value(fields[1] ? "", effects.size - 1);
                valid = valid and: { fields.size >= 2 and: { number.notNil and: { choice.notNil } } };
                newCCs.add(number);
                newChoices.add(choice);
                newScopes.add(fields.drop(2).join(Char.tab));
            };
            valid = valid and: { newPads.asSet.size == 16 and: { newCCs.asSet.size == 5 } };
        };
        if (valid) {
            stopMapped.value;
            padNumbers = newPads.asArray;
            targets = newTargets.asArray;
            ccNumbers = newCCs.asArray;
            ccChoices = newChoices.asArray;
            ccScopes = newScopes.asArray;
            learning = nil;
            apply.value;
            redraw.value;
            status.string_("Loaded " ++ PathName(path).fileName);
        } {
            status.string_("Could not load this MiniLab mapping file");
        };
    };

    window = Window("MiniLab 3 | Super Duper Collider", Rect(120, 150, 936, 576), false)
        .background_(background);
    ~miniLab3Window = window;
    label.value(window, Rect(24, 16, 500, 30), "MiniLab 3", 22);
    input = PopUpMenu(window, Rect(24, 61, 249, 28)).items_(["Auto-detect MiniLab 3"]);
    button.value(window, Rect(280, 61, 64, 28), "Scan", {
        if (MIDIClient.initialized.not) { MIDIClient.init(verbose: false) } { MIDIClient.list };
        inputPorts = MIDIClient.sources;
        input.items_(["Auto-detect MiniLab 3"] ++ inputPorts.collect(_.name));
        input.value_(0);
        status.string_(if (inputPorts.isEmpty) { "No MIDI inputs found" } { "Choose the USB MIDI input" });
    });
    button.value(window, Rect(351, 61, 96, 28), "Connect", {
        controller.connect(if (input.value > 0) { input.value - 1 });
        status.string_(if (controller[\source].isNil) {
            "MiniLab not found. Scan and choose a MIDI input"
        } { "Listening to " ++ controller[\source].name });
    });
    button.value(window, Rect(454, 61, 96, 28), "Disconnect", {
        controller.disconnect;
        status.string_("MIDI disconnected");
    });
    preset = PopUpMenu(window, Rect(613, 61, 144, 28)).items_(["Performance", "Sequencer"]);
    button.value(window, Rect(764, 61, 148, 28), "Load factory preset", {
        reset.value([\performance, \sequencer][preset.value]);
        redraw.value;
        status.string_("Loaded " ++ preset.item);
    });

    padsPanel = CompositeView(window, Rect(24, 108, 544, 385)).background_(panel);
    label.value(padsPanel, Rect(16, 14, 140, 24), "Pads", 16);
    bank = PopUpMenu(padsPanel, Rect(160, 15, 106, 26)).items_(["Bank A", "Bank B"])
        .action_({ |menu| chooseBank.value(menu.value) });
    mode = PopUpMenu(padsPanel, Rect(376, 15, 150, 26)).items_(["Play on click", "Select on click"]);
    pads = Array.fill(8, { |index|
        var x = 16 + ((index % 4) * 129);
        var y = 57 + ((index div: 4) * 86);
        button.value(padsPanel, Rect(x, y, 122, 75), "", {
            selected = index + (bank.value * 8);
            redraw.value;
            if (mode.value == 0) { controller.pad(padNumbers[selected]) };
        });
    });
    noteLabel = label.value(padsPanel, Rect(16, 239, 225, 23), "", 11, muted);
    targetKind = PopUpMenu(padsPanel, Rect(16, 272, 120, 28))
        .items_(["Unassigned", "Sound", "Sequence", "Section", "Stop preset"]).action_({
            var kind = kinds[targetKind.value];
            if (kind == \none or: { kind == \stop }) {
                targets[selected] = [kind, ""];
                apply.value;
                redraw.value;
            } {
                listTargets.value;
            };
        });
    targetName = PopUpMenu(padsPanel, Rect(145, 272, 381, 28)).action_({ |menu|
        if (menu.value > 0) {
            targets[selected] = [kinds[targetKind.value], targetNames[menu.value - 1]];
            apply.value;
            redraw.value;
        };
    });
    button.value(padsPanel, Rect(16, 322, 140, 31), "Learn MIDI note", {
        learning = [\pad, selected];
        status.string_("Strike the MiniLab pad to assign it");
    });
    button.value(padsPanel, Rect(166, 322, 115, 31), "Test pad", {
        controller.pad(padNumbers[selected]);
    });
    button.value(padsPanel, Rect(291, 322, 235, 31), "Stop mapped playback", {
        stopMapped.value;
        status.string_("Mapped playback stopped");
    });

    knobsPanel = CompositeView(window, Rect(584, 108, 328, 385)).background_(panel);
    label.value(knobsPanel, Rect(16, 14, 200, 24), "Knobs", 16);
    knobNames = Array.newClear(5);
    knobs = Array.fill(5, { |index|
        var y = 48 + (index * 56);
        var menu = PopUpMenu(knobsPanel, Rect(72, y, 161, 25)).items_(effects).action_({ |menu|
            ccChoices[index] = menu.value;
            ccScopes[index] = "";
            currentKnob = index;
            apply.value;
            listScopes.value;
            syncKnobs.value;
        });
        var readout = label.value(knobsPanel, Rect(244, y + 25, 70, 20), "", 10, muted);
        var value = Slider(knobsPanel, Rect(16, y + 27, 225, 19)).action_({ |slider|
            var raw = (slider.value * 127).round.asInteger;
            controller.control(ccNumbers[index], raw);
            syncKnobs.value;
        });
        knobNames[index] = button.value(knobsPanel, Rect(16, y, 51, 25), "", {
            currentKnob = index;
            listScopes.value;
        });
        button.value(knobsPanel, Rect(240, y, 71, 25), "Learn", {
            learning = [\cc, index];
            status.string_("Turn the MiniLab knob to assign it");
        });
        [menu, value, readout];
    });
    scopeLabel = label.value(knobsPanel, Rect(16, 340, 116, 26), "", 11, muted);
    scopeMenu = PopUpMenu(knobsPanel, Rect(134, 340, 177, 26)).action_({ |menu|
        ccScopes[currentKnob] = if (menu.value == 0) { "" } { scopeNames[menu.value - 1] };
        apply.value;
        syncKnobs.value;
    });
    status = label.value(window, Rect(24, 516, 576, 34), "Connect the controller or click a pad to play.", 11, muted);
    button.value(window, Rect(613, 516, 93, 31), "Cancel learn", {
        learning = nil;
        status.string_("MIDI learn cancelled");
    });
    button.value(window, Rect(715, 516, 94, 31), "Open map", {
        Dialog.openPanel({ |path| try { loadMap.value(path) } { status.string_("Could not open the mapping file") } });
    });
    button.value(window, Rect(818, 516, 94, 31), "Save map", {
        Dialog.savePanel({ |path| try { saveMap.value(path) } { status.string_("Could not save the mapping file") } });
    });

    padHook = { |note|
        var request = learning;
        var slot = padNumbers.indexOf(note);
        if (request.notNil and: { request[0] == \pad }) {
            learning = nil;
            {
                if (window.isClosed.not) {
                    swapNumber.value(padNumbers, request[1], note);
                    redraw.value;
                    status.string_("Learned note " ++ note);
                };
            }.defer;
            true;
        } {
            if (slot.notNil) { {
                if (window.isClosed.not) { selected = slot; chooseBank.value(slot div: 8) };
            }.defer };
            false;
        };
    };
    ccHook = { |number, value|
        var request = learning;
        var index = ccNumbers.indexOf(number);
        if (request.notNil and: { request[0] == \cc }) {
            learning = nil;
            {
                if (window.isClosed.not) {
                    swapNumber.value(ccNumbers, request[1], number);
                    redraw.value;
                    status.string_("Learned CC " ++ number);
                };
            }.defer;
            true;
        } {
            if (index.notNil) { { if (window.isClosed.not) { syncKnobs.value } }.defer };
            false;
        };
    };

    if (controller[\uiMap].isNil) {
        var name = controller[\presetName];
        reset.value(if (controller[\presetTargets][name].notNil) { name } { \performance });
        preset.value_(if (name == \sequencer) { 1 } { 0 });
    } {
        # padNumbers, targets, ccNumbers, ccChoices, ccScopes = controller[\uiMap];
        apply.value;
    };
    controller[\onPad] = padHook;
    controller[\onControl] = ccHook;
    window.onClose_({
        if (controller[\onPad] === padHook) { controller[\onPad] = nil };
        if (controller[\onControl] === ccHook) { controller[\onControl] = nil };
        if (~miniLab3Window === window) { ~miniLab3Window = nil };
    });
    redraw.value;
    window.front;
};
)
