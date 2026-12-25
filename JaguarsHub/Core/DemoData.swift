import Foundation

/// Made-up orders for the demo account, in place of the coach-only records of real families.
/// 555-01xx numbers and example.com addresses don't belong to anyone.
enum DemoData {
    private static let day = 86_400_000.0
    private static func ago(_ days: Double) -> JSON { .number((Date().timeIntervalSince1970 * 1000 - days * day).rounded()) }

    static let docs: [String: JSON] = [
        "orders/demo1": ["list": .array([
            ["id": "demo1a", "item": "Reversible Uniform", "price": 45, "qty": 1, "size": "L", "number": "7", "player": "Sample Player One",
             "parent": "Sample Parent", "phone": "212-555-0101", "email": "parent1@example.com", "notes": "", "status": "New", "created": ago(1)],
            ["id": "demo1b", "item": "Sublimated Quarter Zipper", "price": 22, "qty": 1, "size": "L", "number": "", "player": "Sample Player One",
             "parent": "Sample Parent", "phone": "212-555-0101", "email": "parent1@example.com", "notes": "", "status": "Paid", "created": ago(3)],
        ])],
        "orders/demo2": ["list": .array([
            ["id": "demo2a", "item": "Sublimated Sweat Suit", "price": 50, "qty": 2, "size": "M", "number": "", "player": "Sample Player Two",
             "parent": "Sample Guardian", "phone": "212-555-0102", "email": "parent2@example.com", "notes": "Pick up at practice",
             "status": "Ready for pickup", "created": ago(9)],
        ])],
    ]
}
