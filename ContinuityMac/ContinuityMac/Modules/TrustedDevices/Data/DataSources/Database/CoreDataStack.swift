import Foundation
import CoreData

/// Database container persistence context for CoreData.
public final class CoreDataStack {
    public static let shared = CoreDataStack()
    
    private init() {}
    
    /// Stub representing the Core Data Persistent Container.
    public lazy var persistentContainer: NSPersistentContainer = {
        let container = NSPersistentContainer(name: "TrustedDevicesModel")
        // No implementation: skip loading persistent stores for Sprint 1 architecture stub
        return container
    }()
    
    /// Managed object context for database transactions.
    public var viewContext: NSManagedObjectContext {
        persistentContainer.viewContext
    }
}
