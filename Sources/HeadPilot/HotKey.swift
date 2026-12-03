import Carbon

/// System-wide keyboard shortcuts (work while other apps are focused, no extra permission needed).
final class HotKeys {
    private var refs: [EventHotKeyRef?] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handlerRef: EventHandlerRef?
    private var nextID: UInt32 = 1

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue().actions[id.id]?()
            return noErr
        }, 1, &spec, me, &handlerRef)
    }

    func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        let id = nextID
        nextID += 1
        actions[id] = action
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                            EventHotKeyID(signature: OSType(0x4850_4C54) /* 'HPLT' */, id: id),
                            GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }

    deinit {
        for case let r? in refs { UnregisterEventHotKey(r) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}
