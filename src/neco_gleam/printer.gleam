import gleam/bit_array
import gleam/list

pub opaque type Printer {
  Printer(chunks: List(BitArray), total_size: Int)
}

pub fn new() -> Printer {
  Printer([], 0)
}

/// Appends one byte, returning `Error(Nil)` for values outside 0 through 255.
pub fn append_byte(printer: Printer, byte: Int) -> Result(Printer, Nil) {
  case byte >= 0 && byte <= 255 {
    True -> Ok(Printer([<<byte:8>>, ..printer.chunks], printer.total_size + 1))
    False -> Error(Nil)
  }
}

pub fn append_bytes(printer: Printer, bytes: BitArray) -> Printer {
  let size = bit_array.byte_size(bytes)
  Printer([bytes, ..printer.chunks], printer.total_size + size)
}

/// Appends the UTF-8 encoding of `string`.
pub fn append_string(printer: Printer, string: String) -> Printer {
  append_bytes(printer, bit_array.from_string(string))
}

pub fn byte_size(printer: Printer) -> Int {
  printer.total_size
}

pub fn to_bit_array(printer: Printer) -> BitArray {
  bit_array.concat(list.reverse(printer.chunks))
}

/// Returns the accumulated bytes as text, with `Error(Nil)` for invalid UTF-8.
pub fn to_string(printer: Printer) -> Result(String, Nil) {
  bit_array.to_string(to_bit_array(printer))
}
