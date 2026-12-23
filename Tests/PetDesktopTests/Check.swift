import Testing

/// `#expect` cannot call mutating functions.
func check(_ ok: Bool, at l: SourceLocation = #_sourceLocation) { #expect(ok, sourceLocation: l) }
