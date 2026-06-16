import Foundation

public protocol StartBleAdvertisingUseCaseProtocol {
    func execute(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String)
}

public final class StartBleAdvertisingUseCase: StartBleAdvertisingUseCaseProtocol {
    @Inject private var bleAdvertiser: BleAdvertiser
    
    public init() {}
    
    public func execute(serviceUUIDString: String, advertisingIdentifier: String, deviceName: String) {
        bleAdvertiser.startAdvertising(
            serviceUUIDString: serviceUUIDString,
            advertisingIdentifier: advertisingIdentifier,
            deviceName: deviceName
        )
    }
}
