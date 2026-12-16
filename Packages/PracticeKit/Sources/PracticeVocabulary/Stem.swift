/// The four instruments Demucs separates a song into. The guitar is in `other`.
public enum Stem: String, CaseIterable, Sendable {
    case drums, bass, other, vocals
}
