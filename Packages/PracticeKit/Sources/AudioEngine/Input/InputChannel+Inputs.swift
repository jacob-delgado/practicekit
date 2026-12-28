import PracticeVocabulary

extension InputChannel {
    /// The inputs read among `count` there are: one, or a pair's two. One
    /// input past them is read on the last, a negative one or none on the
    /// first; a pair with one input there is read on it alone.
    func inputs(among count: Int) -> (first: Int, second: Int?) {
        switch self {
        case .single(let index): (min(max(index, 0), max(count - 1, 0)), nil)
        case .stereoPair: (0, count > 1 ? 1 : nil)
        }
    }
}
