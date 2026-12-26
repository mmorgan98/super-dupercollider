Sound : BaseModule {
    classvar <registry, serverSessions;
    var <graph, <defaults, <defName, <node, <activeNodes;
    var definition, uploads, playToken;

    *initClass {
        registry = Dictionary.new;
        serverSessions = IdentityDictionary.new;
        ServerQuit.add({ |server|
            serverSessions.removeAt(server);
            registry.values.do { |sound| sound.serverQuit(server) };
        });
    }

    *new { |name, graph, defaults = nil|
        ^super.new(name, \Sound).initSound(graph, defaults ? ());
    }

    *named { |name|
        ^registry.at(name.asString);
    }

    initSound { |inGraph, inDefaults|
        var previous = this.class.named(this.name);
        if (previous.notNil) { previous.free };
        graph = inGraph;
        defaults = inDefaults.copy;
        activeNodes = List.new;
        uploads = IdentityDictionary.new;
        playToken = Object.new;
        registry.put(this.name.asString, this);
        ^this;
    }

    setDefaults { |newDefaults = nil|
        defaults = (newDefaults ? ()).copy;
        ^this;
    }

    defaultAmplitude {
        var index = (graph.def.argNames ? []).indexOf(\amp);
        ^defaults[\amp] ?? { if (index.isNil) { 0.2 } { graph.def.prototypeFrame[index] ? 0.2 } };
    }

    buildDefinition {
        var names = graph.def.argNames ? [];
        var values = graph.def.prototypeFrame;
        var fallback = (freq: 440, amp: 0.2, gate: 1, pan: 0, out: 0, pos: 0);
        // A reload gets its own name while already queued hits drain.
        defName = defName ?? { ("snd_" ++ this.name ++ "_" ++ UniqueID.next).asSymbol };
        ^SynthDef(defName, {
            var controls = IdentityDictionary.new;
            var signal;
            names.do { |key, index|
                var initial = values[index] ? (defaults[key] ? (fallback[key] ? 0));
                controls[key] = NamedControl.kr(key, initial);
            };
            fallback.keysValuesDo { |key, initial|
                if (controls[key].isNil) { controls[key] = NamedControl.kr(key, initial) };
            };
            signal = graph.valueArray(names.collect { |key| controls[key] });
            Out.ar(controls[\out], signal);
        });
    }

    prepare { |action, server|
        var session, upload, syncID;
        server = server ? Server.default;
        if (server.serverRunning.not or: { graph.isKindOf(Function).not }) {
            action.value(false);
            ^this;
        };
        session = serverSessions[server];
        if (session.isNil) {
            session = Object.new;
            serverSessions[server] = session;
        };
        upload = uploads[server];
        if (upload.notNil and: { upload[\session] === session }) {
            if (upload[\ready]) { action.value(true) } { upload[\callbacks].add(action) };
            ^this;
        };
        try {
            definition = definition ?? { this.buildDefinition };
        } { |error|
            error.reportError;
            action.value(false);
            ^this;
        };
        upload = (session: session, ready: false, callbacks: List[action]);
        uploads[server] = upload;
        syncID = UniqueID.next;
        upload[\responder] = OSCFunc({
            this.finishUpload(server, upload, true);
        }, '/synced', server.addr, argTemplate: [syncID]);
        SystemClock.sched(3, {
            if (uploads[server] === upload and: { upload[\ready].not }) {
                ("[Sound] Timed out uploading " ++ this.name).warn;
                this.finishUpload(server, upload, false);
            };
            nil;
        });
        try {
            definition.send(server, [\sync, syncID]);
        } { |error|
            error.reportError;
            this.finishUpload(server, upload, false);
        };
        ^this;
    }

    finishUpload { |server, upload, ready|
        var callbacks = upload[\callbacks].copy;
        upload[\responder].free;
        upload[\callbacks].clear;
        upload[\ready] = ready;
        if (ready.not and: { uploads[server] === upload }) { uploads.removeAt(server) };
        callbacks.do { |callback| callback.value(ready) };
    }

    compile {
        ^this.prepare;
    }

    play { |overrides = nil, target, latency|
        var server = if (target.isNil) { Server.default } { target.server };
        var params = defaults.copy;
        var token = playToken;
        if (server.serverRunning.not) {
            "[Sound] Server is not running. Boot with s.boot.".warn;
            ^this;
        };
        if (overrides.isKindOf(Dictionary)) { params.putAll(overrides) };
        this.prepare({ |ready|
            if (ready and: { token === playToken }) {
                this.startNode(server, params, target, latency);
            };
        }, server);
        ^this;
    }

    startNode { |server, params, target, latency|
        var currentNode = Synth.basicNew(defName, server);
        node = currentNode;
        activeNodes.add(currentNode);
        currentNode.onFree({
            activeNodes.remove(currentNode);
            if (node === currentNode) { node = activeNodes.last };
            if (activeNodes.isEmpty) { state = \stopped };
        });
        server.sendBundle(latency, currentNode.newMsg(target, params.asKeyValuePairs));
        state = \playing;
    }

    serverQuit { |server|
        var upload = uploads[server];
        if (upload.notNil) { this.finishUpload(server, upload, false) };
        activeNodes.removeAllSuchThat { |voice| voice.server === server };
        node = activeNodes.last;
        if (activeNodes.isEmpty) { state = \stopped };
    }

    stop {
        playToken = Object.new;
        activeNodes.copy.do { |voice|
            if (voice.server.serverRunning) {
                if (voice.isPlaying) {
                    voice.free;
                } {
                    // The note may already be in a timestamped bundle.
                    voice.server.sendBundle(voice.server.latency, voice.freeMsg);
                };
            };
        };
        activeNodes.clear;
        node = nil;
        state = \stopped;
        ^this;
    }

    seek { |newPosition = 0|
        position = newPosition;
        if (node.notNil and: { node.isPlaying }) { node.set(\pos, newPosition) };
        ^this;
    }

    free {
        var previousName = defName;
        this.stop;
        defName = nil;
        definition = nil;
        uploads.keysValuesDo { |server, upload|
            if (server.serverRunning and: { serverSessions[server] === upload[\session] }) {
                server.sendBundle(server.latency, [\d_free, previousName]);
            };
        };
        uploads.keys.asArray.do { |server| this.finishUpload(server, uploads[server], false) };
        if (this.class.named(this.name) === this) { registry.removeAt(this.name.asString) };
        ^this;
    }
}
