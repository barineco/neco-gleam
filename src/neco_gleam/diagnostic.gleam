import gleam

/// A half-open byte range whose endpoints are non-negative and ordered.
pub opaque type Span {
  Span(start_byte: Int, end_byte: Int)
}

pub type Failure {
  InvalidSpan(start_byte: Int, end_byte: Int)
}

pub type Severity {
  Error
  Warning
  Information
}

pub type Message {
  Message(path: String, span: Span, severity: Severity, text: String)
}

/// Creates `[start_byte, end_byte)`, returning `InvalidSpan` for a negative
/// endpoint or a start greater than the end.
pub fn span_create(start_byte: Int, end_byte: Int) -> Result(Span, Failure) {
  case start_byte < 0 || end_byte < 0 {
    True -> gleam.Error(InvalidSpan(start_byte, end_byte))
    False ->
      case start_byte > end_byte {
        True -> gleam.Error(InvalidSpan(start_byte, end_byte))
        False -> Ok(Span(start_byte, end_byte))
      }
  }
}

pub fn span_start_byte(span: Span) -> Int {
  let Span(start_byte, _end_byte) = span
  start_byte
}

pub fn span_end_byte(span: Span) -> Int {
  let Span(_start_byte, end_byte) = span
  end_byte
}

/// Returns the empty span `[0, 0)`.
pub fn span_zero() -> Span {
  Span(0, 0)
}
