/// Receives completed work of a codec and can stop it by throwing.
///
/// One unit is a record, an element, a token, 16 characters of text or 4096 bytes of compressed
/// data. These take a similar time, so a caller that observes cancellation after a fixed amount
/// of work observes it after a bounded time. The error of the closure reaches the caller of the
/// codec unchanged.
public typealias CodecProgress = (_ work: Int) throws -> Void
