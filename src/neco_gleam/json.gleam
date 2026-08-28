import gleam/bit_array
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/string
import gleam/string_tree
import neco_gleam/scanner

const max_nesting = 128

/// A value that preserves a validated JSON number token.
pub opaque type Number {
  NumberValue(text: String)
}

pub type Value {
  Null
  Bool(value: Bool)
  Number(value: Number)
  String(value: String)
  Array(values: List(Value))
  Object(fields: List(#(String, Value)))
}

pub type Failure {
  Invalid(offset: Int, message: String)
  InvalidUtf8(offset: Int)
  UnexpectedEnd(offset: Int)
  Trailing(offset: Int)
  DuplicateKey(offset: Int, key: String)
  EncodeDuplicateKey(key: String)
}

/// Preserves `text` when it follows the JSON number grammar, with
/// `Error(Nil)` for other strings.
pub fn number_from_string(text: String) -> Result(Number, Nil) {
  let codepoints =
    list.map(string.to_utf_codepoints(text), string.utf_codepoint_to_int)
  case is_valid_number(codepoints) {
    True -> Ok(NumberValue(text))
    False -> Error(Nil)
  }
}

/// Uses the decimal integer spelling as a JSON number token.
pub fn number_from_int(value: Int) -> Number {
  NumberValue(int.to_string(value))
}

fn number_text(number: Number) -> String {
  let NumberValue(text) = number
  text
}

fn is_valid_number(codepoints: List(Int)) -> Bool {
  case codepoints {
    [] -> False
    [45, ..rest] -> is_valid_number_unsigned(rest)
    _ -> is_valid_number_unsigned(codepoints)
  }
}

fn is_valid_number_unsigned(codepoints: List(Int)) -> Bool {
  case codepoints {
    [] -> False
    [48] -> True
    [48, 46, ..] | [48, 101, ..] | [48, 69, ..] ->
      is_valid_number_tail(list.drop(codepoints, 1))
    [48, ..] -> False
    [d, ..] if d >= 49 && d <= 57 ->
      is_valid_number_tail(consume_digits(codepoints))
    _ -> False
  }
}

fn is_valid_number_tail(codepoints: List(Int)) -> Bool {
  case codepoints {
    [] -> True
    [46, ..] -> is_valid_fraction(codepoints)
    [101, ..] | [69, ..] -> is_valid_exponent(codepoints)
    _ -> False
  }
}

fn is_valid_fraction(codepoints: List(Int)) -> Bool {
  case codepoints {
    [46, d, ..rest] if d >= 48 && d <= 57 -> {
      let after_digits = consume_digits(rest)
      is_valid_number_tail(after_digits)
    }
    _ -> False
  }
}

fn is_valid_exponent(codepoints: List(Int)) -> Bool {
  case codepoints {
    [101, s, d, ..rest]
      | [69, s, d, ..rest]
      if { s == 43 || s == 45 } && d >= 48 && d <= 57
    -> {
      consume_digits(rest) == []
    }
    [101, d, ..rest] | [69, d, ..rest] if d >= 48 && d <= 57 -> {
      consume_digits(rest) == []
    }
    _ -> False
  }
}

fn consume_digits(codepoints: List(Int)) -> List(Int) {
  case codepoints {
    [d, ..rest] if d >= 48 && d <= 57 -> consume_digits(rest)
    _ -> codepoints
  }
}

/// Recursively orders object fields by Unicode scalar value while preserving
/// array order, number tokens, and duplicate fields.
pub fn canonicalize(value: Value) -> Value {
  case value {
    Null -> Null
    Bool(_) -> value
    Number(_) -> value
    String(_) -> value
    Array(values) -> Array(list.map(values, canonicalize))
    Object(fields) ->
      Object(
        list.sort(fields, fn(a, b) { compare_strings(a.0, b.0) })
        |> list.map(fn(field) { #(field.0, canonicalize(field.1)) }),
      )
  }
}

fn compare_strings(left: String, right: String) -> order.Order {
  compare_codepoints(
    list.map(string.to_utf_codepoints(left), string.utf_codepoint_to_int),
    list.map(string.to_utf_codepoints(right), string.utf_codepoint_to_int),
  )
}

fn compare_codepoints(left: List(Int), right: List(Int)) -> order.Order {
  case left, right {
    [], [] -> order.Eq
    [], _ -> order.Lt
    _, [] -> order.Gt
    [left_codepoint, ..left_rest], [right_codepoint, ..right_rest] ->
      case int.compare(left_codepoint, right_codepoint) {
        order.Eq -> compare_codepoints(left_rest, right_rest)
        comparison -> comparison
      }
  }
}

/// Encodes deterministic JSON text after ordering object fields. Duplicate
/// object keys produce `EncodeDuplicateKey`.
pub fn encode_text(value: Value) -> Result(String, Failure) {
  case encode_value(canonicalize(value)) {
    Ok(tree) -> Ok(string_tree.to_string(tree))
    Error(failure) -> Error(failure)
  }
}

fn encode_value(value: Value) -> Result(string_tree.StringTree, Failure) {
  case value {
    Null -> Ok(string_tree.from_string("null"))
    Bool(True) -> Ok(string_tree.from_string("true"))
    Bool(False) -> Ok(string_tree.from_string("false"))
    Number(n) -> Ok(string_tree.from_string(number_text(n)))
    String(s) -> Ok(encode_string(s))
    Array(values) -> encode_array(values)
    Object(fields) -> encode_object(fields)
  }
}

fn encode_string(s: String) -> string_tree.StringTree {
  string_tree.from_string("\"")
  |> encode_string_chars(s)
  |> string_tree.append("\"")
}

fn encode_string_chars(
  builder: string_tree.StringTree,
  s: String,
) -> string_tree.StringTree {
  string.to_utf_codepoints(s)
  |> list.fold(builder, fn(b, cp) {
    let n = string.utf_codepoint_to_int(cp)
    case n {
      34 -> string_tree.append(b, "\\\"")
      92 -> string_tree.append(b, "\\\\")
      8 -> string_tree.append(b, "\\b")
      12 -> string_tree.append(b, "\\f")
      10 -> string_tree.append(b, "\\n")
      13 -> string_tree.append(b, "\\r")
      9 -> string_tree.append(b, "\\t")
      _ if n <= 31 -> string_tree.append(b, "\\u" <> hex4(n))
      _ -> {
        let assert Ok(ch) = string.utf_codepoint(n)
        string_tree.append(b, string.from_utf_codepoints([ch]))
      }
    }
  })
}

fn hex4(n: Int) -> String {
  int.to_base16(n)
  |> string.pad_start(4, "0")
  |> string.uppercase
}

fn encode_array(
  values: List(Value),
) -> Result(string_tree.StringTree, Failure) {
  case values {
    [] -> Ok(string_tree.from_string("[]"))
    _ ->
      case encode_array_values(values, []) {
        Ok(parts) ->
          Ok(string_tree.from_string("[" <> string.join(parts, ",") <> "]"))
        Error(failure) -> Error(failure)
      }
  }
}

fn encode_array_values(
  values: List(Value),
  parts: List(String),
) -> Result(List(String), Failure) {
  case values {
    [] -> Ok(list.reverse(parts))
    [value, ..rest] ->
      case encode_value(value) {
        Ok(tree) ->
          encode_array_values(rest, [string_tree.to_string(tree), ..parts])
        Error(failure) -> Error(failure)
      }
  }
}

fn encode_object(
  fields: List(#(String, Value)),
) -> Result(string_tree.StringTree, Failure) {
  case duplicate_key(fields, []) {
    Some(key) -> Error(EncodeDuplicateKey(key))
    None -> encode_object_fields(fields, string_tree.from_string("{"))
  }
}

fn duplicate_key(
  fields: List(#(String, Value)),
  seen: List(String),
) -> Option(String) {
  case fields {
    [] -> None
    [#(key, _), ..rest] -> {
      case list.any(seen, fn(seen_key) { seen_key == key }) {
        True -> Some(key)
        False -> duplicate_key(rest, [key, ..seen])
      }
    }
  }
}

fn encode_object_fields(
  fields: List(#(String, Value)),
  builder: string_tree.StringTree,
) -> Result(string_tree.StringTree, Failure) {
  case fields {
    [] -> Ok(string_tree.append(builder, "}"))
    [field, ..rest] -> {
      case encode_value(field.1) {
        Error(failure) -> Error(failure)
        Ok(value_tree) -> {
          let field_tree =
            encode_string(field.0)
            |> string_tree.append(":")
            |> string_tree.append(string_tree.to_string(value_tree))
          let next = case rest {
            [] -> string_tree.append(builder, string_tree.to_string(field_tree))
            _ ->
              builder
              |> string_tree.append(string_tree.to_string(field_tree))
              |> string_tree.append(",")
          }
          encode_object_fields(rest, next)
        }
      }
    }
  }
}

/// Encodes the UTF-8 bytes of `encode_text` with the same failure values.
pub fn encode(value: Value) -> Result(BitArray, Failure) {
  case encode_text(value) {
    Ok(text) -> Ok(bit_array.from_string(text))
    Error(failure) -> Error(failure)
  }
}

/// Decodes one JSON value from UTF-8 bytes. JSON whitespace may surround the
/// value, while trailing non-whitespace bytes produce `Trailing`. Other typed
/// failures cover invalid UTF-8, invalid JSON, duplicate keys, and nesting at
/// the parser limit.
pub fn decode(bytes: BitArray) -> Result(Value, Failure) {
  case validate_utf8(bytes) {
    Ok(_) -> {
      let s = scanner.new(bytes)
      case parse_value(s, 0) {
        Ok(#(value, s2)) -> {
          let s3 = skip_ws(s2)
          case scanner.is_at_end(s3) {
            True -> Ok(value)
            False -> Error(Trailing(scanner.position(s3)))
          }
        }
        Error(failure) -> Error(failure)
      }
    }
    Error(offset) -> Error(InvalidUtf8(offset))
  }
}

fn validate_utf8(bytes: BitArray) -> Result(Nil, Int) {
  let len = bit_array.byte_size(bytes)
  validate_utf8_loop(bytes, 0, len)
}

fn validate_utf8_loop(bytes: BitArray, i: Int, len: Int) -> Result(Nil, Int) {
  case i >= len {
    True -> Ok(Nil)
    False ->
      case bit_array.slice(bytes, i, 1) {
        Ok(<<b:8>>) ->
          case b {
            _ if b < 0x80 -> validate_utf8_loop(bytes, i + 1, len)
            _ if b < 0xC0 -> Error(i)
            _ if b < 0xE0 -> {
              case read_cont(bytes, i + 1, len) {
                Ok(#(b1, i2)) -> {
                  let cp =
                    int.bitwise_shift_left(int.bitwise_and(b, 0x1F), 6)
                    + int.bitwise_and(b1, 0x3F)
                  case b1 < 0x80 || b1 > 0xBF || cp < 0x80 {
                    True -> Error(i)
                    False -> validate_utf8_loop(bytes, i2, len)
                  }
                }
                Error(_) -> Error(i)
              }
            }
            _ if b < 0xF0 -> {
              case read_cont(bytes, i + 1, len) {
                Ok(#(b1, i2)) ->
                  case read_cont(bytes, i2, len) {
                    Ok(#(b2, i3)) -> {
                      let cp =
                        int.bitwise_shift_left(int.bitwise_and(b, 0x0F), 12)
                        + int.bitwise_shift_left(int.bitwise_and(b1, 0x3F), 6)
                        + int.bitwise_and(b2, 0x3F)
                      case
                        b1 < 0x80
                        || b1 > 0xBF
                        || b2 < 0x80
                        || b2 > 0xBF
                        || { b == 0xE0 && b1 < 0xA0 }
                        || { b == 0xED && b1 > 0x9F }
                        || { cp >= 0xD800 && cp <= 0xDFFF }
                      {
                        True -> Error(i)
                        False -> validate_utf8_loop(bytes, i3, len)
                      }
                    }
                    Error(_) -> Error(i)
                  }
                Error(_) -> Error(i)
              }
            }
            _ if b < 0xF8 -> {
              case read_cont(bytes, i + 1, len) {
                Ok(#(b1, i2)) ->
                  case read_cont(bytes, i2, len) {
                    Ok(#(b2, i3)) ->
                      case read_cont(bytes, i3, len) {
                        Ok(#(b3, i4)) -> {
                          let cp =
                            int.bitwise_shift_left(int.bitwise_and(b, 0x07), 18)
                            + int.bitwise_shift_left(
                              int.bitwise_and(b1, 0x3F),
                              12,
                            )
                            + int.bitwise_shift_left(
                              int.bitwise_and(b2, 0x3F),
                              6,
                            )
                            + int.bitwise_and(b3, 0x3F)
                          case
                            b1 < 0x80
                            || b1 > 0xBF
                            || b2 < 0x80
                            || b2 > 0xBF
                            || b3 < 0x80
                            || b3 > 0xBF
                            || { b == 0xF0 && b1 < 0x90 }
                            || { b == 0xF4 && b1 > 0x8F }
                            || cp > 0x10FFFF
                          {
                            True -> Error(i)
                            False -> validate_utf8_loop(bytes, i4, len)
                          }
                        }
                        Error(_) -> Error(i)
                      }
                    Error(_) -> Error(i)
                  }
                Error(_) -> Error(i)
              }
            }
            _ -> Error(i)
          }
        _ -> Error(i)
      }
  }
}

fn read_cont(bytes: BitArray, i: Int, len: Int) -> Result(#(Int, Int), Nil) {
  case i >= len {
    True -> Error(Nil)
    False ->
      case bit_array.slice(bytes, i, 1) {
        Ok(<<b:8>>) ->
          case b >= 0x80 && b <= 0xBF {
            True -> Ok(#(b, i + 1))
            False -> Error(Nil)
          }
        _ -> Error(Nil)
      }
  }
}

fn parse_value(
  s: scanner.Scanner,
  depth: Int,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let s2 = skip_ws(s)
  case scanner.peek(s2) {
    None -> Error(UnexpectedEnd(scanner.position(s2)))
    Some(110) -> parse_token(s2, "null", Null)
    Some(116) -> parse_token(s2, "true", Bool(True))
    Some(102) -> parse_token(s2, "false", Bool(False))
    Some(34) ->
      case parse_string_value(s2) {
        Ok(#(text, s3)) -> Ok(#(String(text), s3))
        Error(failure) -> Error(failure)
      }
    Some(91) -> parse_array(s2, depth)
    Some(123) -> parse_object(s2, depth)
    Some(b) if b == 45 || { b >= 48 && b <= 57 } -> parse_number(s2)
    Some(_) -> Error(Invalid(scanner.position(s2), "invalid value"))
  }
}

fn parse_token(
  s: scanner.Scanner,
  token_text: String,
  value: Value,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let start = scanner.position(s)
  let len = string.length(token_text)
  case scanner.read_n(s, len) {
    Ok(#(bytes, s2)) ->
      case bit_array.to_string(bytes) {
        Ok(text) if text == token_text -> Ok(#(value, s2))
        _ -> Error(Invalid(start, "invalid token"))
      }
    Error(_) -> Error(UnexpectedEnd(start))
  }
}

fn parse_array(
  s: scanner.Scanner,
  depth: Int,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let start = scanner.position(s)
  case scanner.read(s) {
    Ok(#(91, s2)) -> {
      let new_depth = depth + 1
      case new_depth >= max_nesting {
        True -> Error(Invalid(start, "nesting limit"))
        False -> {
          let s3 = skip_ws(s2)
          case scanner.peek(s3) {
            Some(93) -> {
              let assert Ok(#(_, s4)) = scanner.read(s3)
              Ok(#(Array([]), s4))
            }
            _ -> parse_array_elements(s3, [], new_depth)
          }
        }
      }
    }
    _ -> Error(Invalid(start, "expected array"))
  }
}

fn parse_array_elements(
  s: scanner.Scanner,
  acc: List(Value),
  depth: Int,
) -> Result(#(Value, scanner.Scanner), Failure) {
  case parse_value(s, depth) {
    Ok(#(v, s2)) -> {
      let acc2 = [v, ..acc]
      let s3 = skip_ws(s2)
      case scanner.peek(s3) {
        Some(93) -> {
          let assert Ok(#(_, s4)) = scanner.read(s3)
          Ok(#(Array(list.reverse(acc2)), s4))
        }
        Some(44) -> {
          let assert Ok(#(_, s4)) = scanner.read(s3)
          let s5 = skip_ws(s4)
          parse_array_elements(s5, acc2, depth)
        }
        None -> Error(UnexpectedEnd(scanner.position(s3)))
        _ -> Error(Invalid(scanner.position(s3), "expected , or ]"))
      }
    }
    Error(failure) -> Error(failure)
  }
}

fn parse_object(
  s: scanner.Scanner,
  depth: Int,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let start = scanner.position(s)
  case scanner.read(s) {
    Ok(#(123, s2)) -> {
      let new_depth = depth + 1
      case new_depth >= max_nesting {
        True -> Error(Invalid(start, "nesting limit"))
        False -> {
          let s3 = skip_ws(s2)
          case scanner.peek(s3) {
            Some(125) -> {
              let assert Ok(#(_, s4)) = scanner.read(s3)
              Ok(#(Object([]), s4))
            }
            _ -> parse_object_fields(s3, [], new_depth)
          }
        }
      }
    }
    _ -> Error(Invalid(start, "expected object"))
  }
}

fn parse_object_fields(
  s: scanner.Scanner,
  acc: List(#(String, Value)),
  depth: Int,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let key_start = scanner.position(s)
  case parse_string_value(s) {
    Ok(#(key, s2)) -> {
      case list.any(acc, fn(field) { field.0 == key }) {
        True -> Error(DuplicateKey(key_start, key))
        False -> {
          let s3 = skip_ws(s2)
          case scanner.read(s3) {
            Ok(#(58, s4)) -> {
              let s5 = skip_ws(s4)
              case parse_value(s5, depth) {
                Ok(#(value, s6)) -> {
                  let acc2 = [#(key, value), ..acc]
                  let s7 = skip_ws(s6)
                  case scanner.peek(s7) {
                    Some(125) -> {
                      let assert Ok(#(_, s8)) = scanner.read(s7)
                      Ok(#(Object(list.reverse(acc2)), s8))
                    }
                    Some(44) -> {
                      let assert Ok(#(_, s8)) = scanner.read(s7)
                      let s9 = skip_ws(s8)
                      parse_object_fields(s9, acc2, depth)
                    }
                    None -> Error(UnexpectedEnd(scanner.position(s7)))
                    _ -> Error(Invalid(scanner.position(s7), "expected , or }"))
                  }
                }
                Error(failure) -> Error(failure)
              }
            }
            Ok(#(_, _)) -> Error(Invalid(scanner.position(s3), "expected :"))
            Error(_) -> Error(UnexpectedEnd(scanner.position(s3)))
          }
        }
      }
    }
    Error(failure) -> Error(failure)
  }
}

fn parse_string_value(
  s: scanner.Scanner,
) -> Result(#(String, scanner.Scanner), Failure) {
  let start = scanner.position(s)
  case scanner.read(s) {
    Ok(#(34, s2)) -> parse_string_body(s2, string_tree.new())
    _ -> Error(Invalid(start, "expected string"))
  }
}

fn parse_string_body(
  s: scanner.Scanner,
  builder: string_tree.StringTree,
) -> Result(#(String, scanner.Scanner), Failure) {
  case scanner.peek(s) {
    None -> Error(UnexpectedEnd(scanner.position(s)))
    Some(34) -> {
      let assert Ok(#(_, s2)) = scanner.read(s)
      Ok(#(string_tree.to_string(builder), s2))
    }
    Some(92) -> {
      let assert Ok(#(_, s2)) = scanner.read(s)
      parse_escape(s2, builder)
    }
    Some(b) if b < 32 -> Error(Invalid(scanner.position(s), "invalid string"))
    Some(b) -> {
      let width = utf8_width(b)
      case scanner.read_n(s, width) {
        Ok(#(bytes, s2)) -> {
          let assert Ok(text) = bit_array.to_string(bytes)
          parse_string_body(s2, string_tree.append(builder, text))
        }
        Error(_) -> Error(UnexpectedEnd(scanner.position(s)))
      }
    }
  }
}

fn parse_escape(
  s: scanner.Scanner,
  builder: string_tree.StringTree,
) -> Result(#(String, scanner.Scanner), Failure) {
  case scanner.read(s) {
    Error(_) -> Error(UnexpectedEnd(scanner.position(s)))
    Ok(#(byte, s2)) -> {
      case byte {
        34 -> parse_string_body(s2, string_tree.append(builder, "\""))
        92 -> parse_string_body(s2, string_tree.append(builder, "\\"))
        47 -> parse_string_body(s2, string_tree.append(builder, "/"))
        98 -> parse_string_body(s2, string_tree.append(builder, "\u{0008}"))
        102 -> parse_string_body(s2, string_tree.append(builder, "\u{000C}"))
        110 -> parse_string_body(s2, string_tree.append(builder, "\n"))
        114 -> parse_string_body(s2, string_tree.append(builder, "\r"))
        116 -> parse_string_body(s2, string_tree.append(builder, "\t"))
        117 -> parse_unicode_escape(s2, builder)
        _ -> Error(Invalid(scanner.position(s), "invalid escape"))
      }
    }
  }
}

fn parse_unicode_escape(
  s: scanner.Scanner,
  builder: string_tree.StringTree,
) -> Result(#(String, scanner.Scanner), Failure) {
  let offset = scanner.position(s)
  case scanner.read_n(s, 4) {
    Ok(#(bytes, s2)) ->
      case parse_hex_bytes(bytes) {
        Ok(high) if high >= 0xD800 && high <= 0xDBFF ->
          parse_surrogate_pair(s2, builder, offset, high)
        Ok(codepoint) if codepoint >= 0xDC00 && codepoint <= 0xDFFF ->
          Error(Invalid(offset, "lone surrogate"))
        Ok(codepoint) -> {
          let assert Ok(cp) = string.utf_codepoint(codepoint)
          let text = string.from_utf_codepoints([cp])
          parse_string_body(s2, string_tree.append(builder, text))
        }
        Error(_) -> Error(Invalid(offset, "invalid escape"))
      }
    Error(_) -> Error(UnexpectedEnd(offset))
  }
}

fn parse_surrogate_pair(
  s: scanner.Scanner,
  builder: string_tree.StringTree,
  offset: Int,
  high: Int,
) -> Result(#(String, scanner.Scanner), Failure) {
  case scanner.read_n(s, 2) {
    Ok(#(<<92, 117>>, s2)) ->
      case scanner.read_n(s2, 4) {
        Ok(#(bytes, s3)) ->
          case parse_hex_bytes(bytes) {
            Ok(low) if low >= 0xDC00 && low <= 0xDFFF -> {
              let scalar = 0x10000 + { high - 0xD800 } * 0x400 + low - 0xDC00
              let assert Ok(cp) = string.utf_codepoint(scalar)
              let text = string.from_utf_codepoints([cp])
              parse_string_body(s3, string_tree.append(builder, text))
            }
            _ -> Error(Invalid(offset, "invalid surrogate pair"))
          }
        Error(_) -> Error(Invalid(offset, "invalid surrogate pair"))
      }
    _ -> Error(Invalid(offset, "invalid surrogate pair"))
  }
}

fn parse_hex_bytes(bytes: BitArray) -> Result(Int, Nil) {
  let size = bit_array.byte_size(bytes)
  do_parse_hex_bytes(bytes, 0, 0, size)
}

fn do_parse_hex_bytes(
  bytes: BitArray,
  i: Int,
  acc: Int,
  size: Int,
) -> Result(Int, Nil) {
  case i >= size {
    True -> Ok(acc)
    False ->
      case bit_array.slice(bytes, i, 1) {
        Ok(<<b:8>>) if b >= 48 && b <= 57 ->
          do_parse_hex_bytes(bytes, i + 1, acc * 16 + b - 48, size)
        Ok(<<b:8>>) if b >= 65 && b <= 70 ->
          do_parse_hex_bytes(bytes, i + 1, acc * 16 + b - 55, size)
        Ok(<<b:8>>) if b >= 97 && b <= 102 ->
          do_parse_hex_bytes(bytes, i + 1, acc * 16 + b - 87, size)
        _ -> Error(Nil)
      }
  }
}

fn parse_number(
  s: scanner.Scanner,
) -> Result(#(Value, scanner.Scanner), Failure) {
  let start = scanner.position(s)
  let #(sign_text, s1) = case scanner.peek(s) {
    Some(45) -> {
      let assert Ok(#(_, s2)) = scanner.read(s)
      #("-", s2)
    }
    _ -> #("", s)
  }
  case scanner.peek(s1) {
    Some(d) if d >= 48 && d <= 57 -> {
      let #(int_text, s2) = case d {
        48 -> {
          let assert Ok(#(_, s_after)) = scanner.read(s1)
          #("0", s_after)
        }
        _ -> read_digits(s1)
      }
      case scanner.peek(s2) {
        Some(46) -> {
          let frac_start = scanner.position(s2)
          let assert Ok(#(_, s3)) = scanner.read(s2)
          case scanner.peek(s3) {
            Some(d2) if d2 >= 48 && d2 <= 57 -> {
              let #(digits, s4) = read_digits(s3)
              parse_number_exponent(
                s4,
                start,
                sign_text,
                int_text,
                "." <> digits,
              )
            }
            _ -> Error(Invalid(frac_start, "invalid number"))
          }
        }
        _ -> parse_number_exponent(s2, start, sign_text, int_text, "")
      }
    }
    _ -> Error(Invalid(start, "invalid number"))
  }
}

fn parse_number_exponent(
  s: scanner.Scanner,
  start: Int,
  sign_text: String,
  int_text: String,
  frac_text: String,
) -> Result(#(Value, scanner.Scanner), Failure) {
  case scanner.peek(s) {
    Some(101) | Some(69) -> {
      let exp_start = scanner.position(s)
      let assert Ok(#(exp_byte, s2)) = scanner.read(s)
      let exp_char = byte_to_string(exp_byte)
      let #(sign_text2, s3) = case scanner.peek(s2) {
        Some(43) | Some(45) -> {
          let assert Ok(#(sign_byte, s4)) = scanner.read(s2)
          #(byte_to_string(sign_byte), s4)
        }
        _ -> #("", s2)
      }
      case scanner.peek(s3) {
        Some(d) if d >= 48 && d <= 57 -> {
          let #(digits, s4) = read_digits(s3)
          let text =
            sign_text
            <> int_text
            <> frac_text
            <> exp_char
            <> sign_text2
            <> digits
          case number_from_string(text) {
            Ok(n) -> Ok(#(Number(n), s4))
            Error(_) -> Error(Invalid(start, "invalid number"))
          }
        }
        _ -> Error(Invalid(exp_start, "invalid number"))
      }
    }
    _ -> {
      let text = sign_text <> int_text <> frac_text
      case number_from_string(text) {
        Ok(n) -> Ok(#(Number(n), s))
        Error(_) -> Error(Invalid(start, "invalid number"))
      }
    }
  }
}

fn read_digits(s: scanner.Scanner) -> #(String, scanner.Scanner) {
  let assert Ok(#(byte, s2)) = scanner.read(s)
  let ch = byte_to_string(byte)
  let #(rest, s3) = read_more_digits(s2)
  #(ch <> rest, s3)
}

fn read_more_digits(s: scanner.Scanner) -> #(String, scanner.Scanner) {
  case scanner.peek(s) {
    Some(d) if d >= 48 && d <= 57 -> {
      let assert Ok(#(byte, s2)) = scanner.read(s)
      let ch = byte_to_string(byte)
      let #(rest, s3) = read_more_digits(s2)
      #(ch <> rest, s3)
    }
    _ -> #("", s)
  }
}

fn byte_to_string(byte: Int) -> String {
  let assert Ok(text) = bit_array.to_string(<<byte:8>>)
  text
}

fn utf8_width(byte: Int) -> Int {
  case byte {
    _ if byte < 0x80 -> 1
    _ if byte < 0xE0 -> 2
    _ if byte < 0xF0 -> 3
    _ -> 4
  }
}

fn skip_ws(s: scanner.Scanner) -> scanner.Scanner {
  case scanner.peek(s) {
    Some(9) | Some(10) | Some(13) | Some(32) -> {
      let assert Ok(#(_, s2)) = scanner.read(s)
      skip_ws(s2)
    }
    _ -> s
  }
}
