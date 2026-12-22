extension Optional where Wrapped: Identifiable {
    /// Clears what an alert showed, `shown`, as the alert is dismissed:
    /// one said since stays, to be said in turn. An alert hands its
    /// binding back after the button's action has run, and Try Again's
    /// may have said a second failure by then.
    public mutating func dismiss(_ shown: Wrapped.ID?) {
        if self?.id == shown { self = nil }
    }
}
