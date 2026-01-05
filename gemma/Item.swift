//
//  Item.swift
//  gemma
//
//  Created by Philip Eyram Djokoto on 05/01/2026.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
