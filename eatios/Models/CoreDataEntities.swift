//
//  CoreDataEntities.swift
//  eatios
//
//  Created by DevilDI on 2025/12/24.
//

import Foundation
import CoreData

@objc(Article)
public class Article: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var title: String?
    @NSManaged public var content: String?
    @NSManaged public var url: String?
    @NSManaged public var timestamp: Date?
}

@objc(Event)
public class Event: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var type: String?
    @NSManaged public var timestamp: Date?
    @NSManaged public var imagePath: String?
}

@objc(HealthData)
public class HealthData: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID?
    @NSManaged public var type: String?
    @NSManaged public var timestamp: Date?
    @NSManaged public var value1: Double
    @NSManaged public var value2: Double
}
