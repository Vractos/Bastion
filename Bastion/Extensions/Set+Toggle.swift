extension Set {
    /// Takes `member` out when it is in the set, and puts it in when it is not: what a tap on
    /// a chip that can be chosen and unchosen does.
    mutating func toggle(_ member: Element) {
        if contains(member) {
            remove(member)
        } else {
            insert(member)
        }
    }
}
