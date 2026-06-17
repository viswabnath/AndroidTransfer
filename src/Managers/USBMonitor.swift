// src/Managers/USBMonitor.swift
import Foundation
import IOKit
import IOKit.usb

public class USBMonitor {
    public static let shared = USBMonitor()
    
    private var notificationPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var runLoopSource: CFRunLoopSource?
    
    public var onDeviceChange: (() -> Void)?
    
    private init() {}
    
    public func start() {
        // Create the notification port
        notificationPort = IONotificationPortCreate(kIOMainPortDefault)
        guard let port = notificationPort else {
            print("[USBMonitor] Failed to create IOKit notification port")
            return
        }
        
        // Add run loop source
        runLoopSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .defaultMode)
        
        // Define matching dictionaries (need copies because matching consumes dictionary)
        let matchingDict = IOServiceMatching(kIOUSBDeviceClassName) as NSMutableDictionary
        let addedDict = matchingDict.mutableCopy() as! NSMutableDictionary
        let removedDict = matchingDict.mutableCopy() as! NSMutableDictionary
        
        let selfPtr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        
        // Register attach notification
        let addResult = IOServiceAddMatchingNotification(
            port,
            kIOPublishNotification,
            addedDict,
            { (refcon, iterator) in
                guard let refcon = refcon else { return }
                let monitor = Unmanaged<USBMonitor>.fromOpaque(refcon).takeUnretainedValue()
                monitor.processDevices(iterator: iterator)
            },
            selfPtr,
            &addedIterator
        )
        
        // Register detach notification
        let removeResult = IOServiceAddMatchingNotification(
            port,
            kIOTerminatedNotification,
            removedDict,
            { (refcon, iterator) in
                guard let refcon = refcon else { return }
                let monitor = Unmanaged<USBMonitor>.fromOpaque(refcon).takeUnretainedValue()
                monitor.processDevices(iterator: iterator)
            },
            selfPtr,
            &removedIterator
        )
        
        if addResult != KERN_SUCCESS || removeResult != KERN_SUCCESS {
            print("[USBMonitor] Failed to register USB notifications")
            return
        }
        
        // Arm iterators by draining existing devices once
        processDevices(iterator: addedIterator)
        processDevices(iterator: removedIterator)
        print("[USBMonitor] Started monitoring USB events")
    }
    
    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .defaultMode)
            runLoopSource = nil
        }
        if let port = notificationPort {
            IONotificationPortDestroy(port)
            notificationPort = nil
        }
        if addedIterator != 0 {
            IOObjectRelease(addedIterator)
            addedIterator = 0
        }
        if removedIterator != 0 {
            IOObjectRelease(removedIterator)
            removedIterator = 0
        }
        print("[USBMonitor] Stopped monitoring USB events")
    }
    
    private func processDevices(iterator: io_iterator_t) {
        var service = IOIteratorNext(iterator)
        var changed = false
        while service != 0 {
            changed = true
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        if changed {
            onDeviceChange?()
        }
    }
}
