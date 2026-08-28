import gleam/bit_array
import gleam/option.{type Option, None, Some}
import neco_gleam/diagnostic.{type Failure, type Span, span_create}

pub opaque type Scanner {
  Scanner(source: BitArray, position: Int)
}

pub fn new(source: BitArray) -> Scanner {
  Scanner(source, 0)
}

pub fn position(scanner: Scanner) -> Int {
  scanner.position
}

pub fn length(scanner: Scanner) -> Int {
  bit_array.byte_size(scanner.source)
}

pub fn is_at_end(scanner: Scanner) -> Bool {
  scanner.position == bit_array.byte_size(scanner.source)
}

pub fn remaining(scanner: Scanner) -> Int {
  bit_array.byte_size(scanner.source) - scanner.position
}

/// Returns the current byte while preserving the scanner position, or `None`
/// at the end of the input.
pub fn peek(scanner: Scanner) -> Option(Int) {
  case bit_array.slice(scanner.source, scanner.position, 1) {
    Ok(<<byte:8>>) -> Some(byte)
    _ -> None
  }
}

/// Reads one byte and advances the returned scanner. End of input produces
/// `Error(Nil)` while the input scanner remains available to the caller.
pub fn read(scanner: Scanner) -> Result(#(Int, Scanner), Nil) {
  case read_n(scanner, 1) {
    Ok(#(<<byte:8>>, next)) -> Ok(#(byte, next))
    _ -> Error(Nil)
  }
}

/// Reads exactly `n` bytes and advances the returned scanner. A negative count
/// or insufficient input produces `Error(Nil)`. A zero count returns an empty
/// bit array and the input scanner.
pub fn read_n(
  scanner: Scanner,
  take n: Int,
) -> Result(#(BitArray, Scanner), Nil) {
  case n < 0 {
    True -> Error(Nil)
    False ->
      case n == 0 {
        True -> Ok(#(<<>>, scanner))
        False ->
          case bit_array.slice(scanner.source, scanner.position, n) {
            Ok(bytes) ->
              Ok(#(bytes, Scanner(scanner.source, scanner.position + n)))
            Error(_) -> Error(Nil)
          }
      }
  }
}

pub fn remaining_bytes(scanner: Scanner) -> BitArray {
  case bit_array.slice(scanner.source, scanner.position, remaining(scanner)) {
    Ok(bytes) -> bytes
    Error(_) -> <<>>
  }
}

/// Creates `[start, position(scanner))`, returning `InvalidSpan` for a negative
/// start or a start greater than the current position.
pub fn span(scanner: Scanner, from start: Int) -> Result(Span, Failure) {
  span_create(start, scanner.position)
}
