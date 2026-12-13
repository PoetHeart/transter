/// Owned by a single actor. Only the dictionary retains nodes, so clearing a
/// large cache never has to release a recursive chain of strong references.
package final class LRUCache<Key: Hashable, Value> {
    private final class Node {
        let key: Key
        var value: Value
        weak var older: Node?
        weak var newer: Node?
        init(_ key: Key, _ value: Value) {
            self.key = key
            self.value = value
        }
    }

    private let capacity: Int
    private var nodes: [Key: Node] = [:]
    private var oldest: Node?
    private var newest: Node?
    package var count: Int { nodes.count }
    package var newestKey: Key? { newest?.key }

    package init(capacity: Int) {
        precondition(capacity > 0)
        self.capacity = capacity
    }

    package func get(_ key: Key) -> Value? {
        guard let node = nodes[key] else { return nil }
        promote(node)
        return node.value
    }

    package func set(_ value: Value, for key: Key) {
        if let node = nodes[key] {
            node.value = value
            promote(node)
        } else {
            let node = Node(key, value)
            nodes[key] = node
            append(node)
            if count > capacity { trim(to: capacity) }
        }
    }

    package func trim(to limit: Int) {
        if limit <= 0 {
            newest = nil
            oldest = nil
            nodes.removeAll()
            return
        }
        while count > limit, let victim = oldest {
            oldest = victim.newer
            oldest?.older = nil
            nodes[victim.key] = nil
        }
    }

    package func mapOldestFirst<T>(_ transform: (Key, Value) -> T) -> [T] {
        var result: [T] = []
        result.reserveCapacity(count)
        var current = oldest
        while let node = current {
            result.append(transform(node.key, node.value))
            current = node.newer
        }
        return result
    }

    private func promote(_ node: Node) {
        guard node !== newest else { return }
        if node === oldest { oldest = node.newer }
        node.older?.newer = node.newer
        node.newer?.older = node.older
        append(node)
    }

    private func append(_ node: Node) {
        node.older = newest
        node.newer = nil
        newest?.newer = node
        newest = node
        if oldest == nil { oldest = node }
    }
}
