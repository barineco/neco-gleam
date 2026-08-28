import gleam
import gleam/bit_array
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import gleeunit
import gleeunit/should
import neco_gleam/diagnostic.{
  type Severity, Error, Information, InvalidSpan, Message, Warning, span_create,
  span_end_byte, span_start_byte, span_zero,
}
import neco_gleam/digest
import neco_gleam/json
import neco_gleam/printer
import neco_gleam/scanner
import shared_vectors

pub fn main() {
  gleeunit.main()
}

pub fn span_zero_is_zero_test() {
  span_zero()
  |> span_start_byte
  |> should.equal(0)

  span_zero()
  |> span_end_byte
  |> should.equal(0)
}

pub fn span_create_point_span_test() {
  let assert Ok(span) = span_create(2, 2)

  span_start_byte(span)
  |> should.equal(2)

  span_end_byte(span)
  |> should.equal(2)
}

pub fn span_create_valid_span_test() {
  let assert Ok(span) = span_create(1, 5)

  span_start_byte(span)
  |> should.equal(1)

  span_end_byte(span)
  |> should.equal(5)
}

pub fn span_create_start_greater_than_end_test() {
  span_create(5, 2)
  |> should.equal(gleam.Error(InvalidSpan(5, 2)))
}

pub fn span_create_negative_start_test() {
  span_create(-1, 3)
  |> should.equal(gleam.Error(InvalidSpan(-1, 3)))
}

pub fn span_create_negative_end_test() {
  span_create(3, -1)
  |> should.equal(gleam.Error(InvalidSpan(3, -1)))
}

pub fn span_create_both_negative_test() {
  span_create(-2, -5)
  |> should.equal(gleam.Error(InvalidSpan(-2, -5)))
}

pub fn span_create_zero_span_test() {
  let assert Ok(span) = span_create(0, 0)

  span_start_byte(span)
  |> should.equal(0)

  span_end_byte(span)
  |> should.equal(0)
}

pub fn span_create_large_value_test() {
  let assert Ok(span) = span_create(0, 1_000_000_000_000_000)

  span_start_byte(span)
  |> should.equal(0)

  span_end_byte(span)
  |> should.equal(1_000_000_000_000_000)
}

pub fn severity_variants_exist_test() {
  let _error: Severity = Error
  let _warning: Severity = Warning
  let _information: Severity = Information

  should.equal(True, True)
}

pub fn message_constructable_test() {
  let assert Ok(span) = span_create(1, 5)
  let message =
    Message(
      path: "test.gleam",
      span: span,
      severity: Error,
      text: "diagnostic message",
    )

  message.path
  |> should.equal("test.gleam")

  message.span
  |> span_start_byte
  |> should.equal(1)

  message.span
  |> span_end_byte
  |> should.equal(5)

  message.severity
  |> should.equal(Error)

  message.text
  |> should.equal("diagnostic message")
}

pub fn scanner_new_position_zero_test() {
  scanner.new(<<>>)
  |> scanner.position
  |> should.equal(0)
}

pub fn scanner_read_single_byte_test() {
  let s = scanner.new(<<65>>)
  let assert Ok(#(byte, next)) = scanner.read(s)

  byte |> should.equal(65)
  next |> scanner.position |> should.equal(1)
}

pub fn scanner_read_empty_test() {
  let s = scanner.new(<<>>)
  s |> scanner.read |> should.equal(gleam.Error(Nil))
  s |> scanner.peek |> should.equal(None)
  scanner.read_n(s, 0) |> should.equal(Ok(#(<<>>, s)))
}

pub fn scanner_read_n_multiple_bytes_test() {
  let s = scanner.new(<<1, 2, 3, 4, 5>>)
  let assert Ok(#(bytes, next)) = scanner.read_n(s, 3)

  bytes |> should.equal(<<1, 2, 3>>)
  next |> scanner.position |> should.equal(3)
}

pub fn scanner_read_n_beyond_end_test() {
  scanner.new(<<1, 2>>)
  |> scanner.read_n(5)
  |> should.equal(gleam.Error(Nil))
}

pub fn scanner_read_after_end_test() {
  let s = scanner.new(<<1, 2>>)
  let assert Ok(#(_, after_two)) = scanner.read_n(s, 2)
  after_two |> scanner.read |> should.equal(gleam.Error(Nil))
  after_two |> scanner.read_n(1) |> should.equal(gleam.Error(Nil))
  after_two |> scanner.position |> should.equal(2)
}

pub fn scanner_read_n_zero_test() {
  let s = scanner.new(<<1, 2>>)
  scanner.read_n(s, 0) |> should.equal(Ok(#(<<>>, s)))
}

pub fn scanner_peek_test() {
  let s = scanner.new(<<7, 8>>)
  s |> scanner.peek |> should.equal(Some(7))

  let assert Ok(#(_, next)) = scanner.read(s)
  next |> scanner.peek |> should.equal(Some(8))

  let assert Ok(#(_, last)) = scanner.read(next)
  last |> scanner.peek |> should.equal(None)
}

pub fn scanner_is_at_end_test() {
  scanner.new(<<>>) |> scanner.is_at_end |> should.equal(True)

  let s = scanner.new(<<1>>)
  let assert Ok(#(_, next)) = scanner.read(s)
  next |> scanner.is_at_end |> should.equal(True)
}

pub fn scanner_span_from_start_test() {
  let s = scanner.new(<<1, 2, 3, 4, 5>>)
  let assert Ok(#(_, next)) = scanner.read_n(s, 3)

  scanner.span(next, from: 0) |> should.equal(span_create(0, 3))
}

pub fn scanner_span_invalid_start_test() {
  let s = scanner.new(<<1, 2, 3>>)
  let assert Ok(#(_, next)) = scanner.read(s)

  scanner.span(next, from: 5) |> should.equal(span_create(5, 1))
}

pub fn scanner_span_invalid_from_end_test() {
  let s = scanner.new(<<1, 2, 3, 4, 5>>)
  let assert Ok(#(_, next)) = scanner.read_n(s, 3)

  scanner.span(next, from: 5) |> should.equal(span_create(5, 3))
}

pub fn scanner_newline_sequence_test() {
  let s = scanner.new(<<10, 10, 10>>)
  let assert Ok(#(a, after_a)) = scanner.read(s)
  let assert Ok(#(b, after_b)) = scanner.read(after_a)
  let assert Ok(#(c, after_c)) = scanner.read(after_b)

  a |> should.equal(10)
  b |> should.equal(10)
  c |> should.equal(10)
  after_c |> scanner.position |> should.equal(3)
  after_c |> scanner.is_at_end |> should.equal(True)
  scanner.span(after_c, from: 0) |> should.equal(span_create(0, 3))
}

pub fn scanner_utf8_byte_level_test() {
  let s = scanner.new(<<0xE6, 0x97, 0xA5, 0x0A, 0xE6, 0x9C, 0xAC>>)
  let assert Ok(#(a, s1)) = scanner.read(s)
  let assert Ok(#(b, s2)) = scanner.read(s1)
  let assert Ok(#(c, s3)) = scanner.read(s2)
  let assert Ok(#(newline, _s4)) = scanner.read(s3)

  a |> should.equal(0xE6)
  b |> should.equal(0x97)
  c |> should.equal(0xA5)
  newline |> should.equal(0x0A)
}

pub fn printer_new_empty_test() {
  let p = printer.new()
  p |> printer.byte_size |> should.equal(0)
  p |> printer.to_bit_array |> should.equal(<<>>)
}

pub fn printer_append_byte_test() {
  let assert Ok(p) = printer.new() |> printer.append_byte(65)
  p |> printer.to_bit_array |> should.equal(<<65>>)
}

pub fn printer_append_byte_invalid_test() {
  let p = printer.new()
  p |> printer.append_byte(256) |> should.equal(gleam.Error(Nil))
  p |> printer.append_byte(-1) |> should.equal(gleam.Error(Nil))
}

pub fn printer_append_bytes_test() {
  let p = printer.new() |> printer.append_bytes(<<1, 2, 3>>)
  p |> printer.to_bit_array |> should.equal(<<1, 2, 3>>)
}

pub fn printer_append_string_test() {
  let p = printer.new() |> printer.append_string("hello")
  p |> printer.to_bit_array |> should.equal(bit_array.from_string("hello"))
}

pub fn printer_multiple_appends_test() {
  let assert Ok(p1) = printer.new() |> printer.append_byte(65)
  let p2 = p1 |> printer.append_bytes(<<66, 67>>)
  let p3 = p2 |> printer.append_string("D")

  p3 |> printer.to_bit_array |> should.equal(<<65, 66, 67, 68>>)
}

pub fn printer_to_string_test() {
  let p = printer.new() |> printer.append_string("hello 世界")
  p |> printer.to_string |> should.equal(Ok("hello 世界"))
}

pub fn printer_large_append_test() {
  let p =
    list.repeat(0, 100_000)
    |> list.fold(printer.new(), fn(p, _) {
      let assert Ok(next) = printer.append_byte(p, 65)
      next
    })
  p |> printer.byte_size |> should.equal(100_000)
  p |> printer.to_bit_array |> bit_array.byte_size |> should.equal(100_000)
}

fn json_number(text: String) -> json.Number {
  let assert Ok(n) = json.number_from_string(text)
  n
}

pub fn json_number_from_string_invalid_test() {
  json.number_from_string("1.")
  |> should.equal(gleam.Error(Nil))
}

pub fn json_number_from_string_valid_test() {
  should.equal(json.number_from_int(7), json_number("7"))

  let assert Ok(n1) = json.number_from_string("1e5")
  should.equal(n1, json_number("1e5"))

  let assert Ok(n2) = json.number_from_string("1E5")
  should.equal(n2, json_number("1E5"))

  let assert Ok(n3) = json.number_from_string("0e0")
  should.equal(n3, json_number("0e0"))

  let assert Ok(n4) = json.number_from_string("1e+5")
  should.equal(n4, json_number("1e+5"))

  let assert Ok(n5) = json.number_from_string("1e-5")
  should.equal(n5, json_number("1e-5"))
}

fn ff_bytes(n: Int) -> BitArray {
  list.repeat(<<0xFF:8>>, n)
  |> bit_array.concat
}

pub fn digest_55_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(55))
  digest.to_hex(d)
  |> should.equal(
    "aadaed00a3c5fbb8072ae7f1984ba8199fbe5272de427d11eaf31583af37db51",
  )
}

pub fn digest_56_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(56))
  digest.to_hex(d)
  |> should.equal(
    "528ff50ab05e77bbbd224a9ec86165dbb6824a9a9efb544be0a1d57d5b416457",
  )
}

pub fn digest_63_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(63))
  digest.to_hex(d)
  |> should.equal(
    "d12449c8124182545ae91924286cc6af13528bcf62a5ddbd5e00b891fffc1b48",
  )
}

pub fn digest_64_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(64))
  digest.to_hex(d)
  |> should.equal(
    "8667e718294e9e0df1d30600ba3eeb201f764aad2dad72748643e4a285e1d1f7",
  )
}

pub fn digest_65_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(65))
  digest.to_hex(d)
  |> should.equal(
    "855c9a28fff2bbbd71327165554a00c6fdd44d5d58c1f12b8fdff29b5d67f001",
  )
}

pub fn digest_1000_ff_test() {
  let assert Ok(d) = digest.sha256(ff_bytes(1000))
  digest.to_hex(d)
  |> should.equal(
    "b4f73dff046400b76728ab32619e3d89e00132653725f660c62ab9fca975b372",
  )
}

pub fn digest_invalid_bit_size_7_test() {
  digest.sha256(<<127:7>>)
  |> should.equal(gleam.Error(digest.InvalidBitSize(7)))
}

pub fn digest_invalid_bit_size_3_test() {
  digest.sha256(<<2:3>>)
  |> should.equal(gleam.Error(digest.InvalidBitSize(3)))
}

pub fn digest_to_hex_leading_zero_test() {
  let assert Ok(d) =
    digest.sha256(bit_array.from_string(string.repeat("x", 119)))
  digest.to_hex(d)
  |> should.equal(
    "000b48d4edf0fa7bee3c6236ecd2785baa5db4eeb8bb54341b029e0d9fa5fb0c",
  )
}

pub fn digest_to_bit_array_size_test() {
  let assert Ok(d) = digest.sha256(bit_array.from_string("hello"))
  digest.to_bit_array(d)
  |> bit_array.byte_size
  |> should.equal(32)
}

fn digest_vector_passes(entry: #(String, BitArray, String)) -> Bool {
  let assert Ok(d) = digest.sha256(entry.1)
  digest.to_hex(d) == entry.2
}

pub fn digest_shared_vectors_test() {
  shared_vectors.digest_vectors()
  |> list.filter(fn(v) { !digest_vector_passes(v) })
  |> list.map(fn(v) { v.0 })
  |> should.equal([])
}

fn json_vector_passes(vector: shared_vectors.JsonVector) -> Bool {
  let input_bytes = case vector.input {
    shared_vectors.Json(text) -> bit_array.from_string(text)
    shared_vectors.Hex(hex) -> {
      let assert Ok(bytes) = bit_array.base16_decode(hex)
      bytes
    }
  }
  case vector.expected, json.decode(input_bytes) {
    shared_vectors.Ok(expected), Ok(value) ->
      json.encode_text(value) == Ok(expected)
    shared_vectors.Error("invalid"), gleam.Error(json.Invalid(_, _)) -> True
    shared_vectors.Error("invalid-utf8"), gleam.Error(json.InvalidUtf8(_)) ->
      True
    shared_vectors.Error("unexpected-end"), gleam.Error(json.UnexpectedEnd(_))
    -> True
    shared_vectors.Error("trailing"), gleam.Error(json.Trailing(_)) -> True
    shared_vectors.Error("duplicate-key"), gleam.Error(json.DuplicateKey(_, _))
    -> True
    _, _ -> False
  }
}

pub fn json_shared_vectors_test() {
  shared_vectors.json_vectors()
  |> list.filter(fn(v) { !json_vector_passes(v) })
  |> list.map(fn(v) { v.name })
  |> should.equal([])
}

fn json_semantically_equal(left: json.Value, right: json.Value) -> Bool {
  case left {
    json.Null ->
      case right {
        json.Null -> True
        _ -> False
      }
    json.Bool(left_value) ->
      case right {
        json.Bool(right_value) -> left_value == right_value
        _ -> False
      }
    json.String(left_value) ->
      case right {
        json.String(right_value) -> left_value == right_value
        _ -> False
      }
    json.Number(left_value) ->
      case right {
        json.Number(right_value) ->
          json.encode_text(json.Number(left_value))
          == json.encode_text(json.Number(right_value))
        _ -> False
      }
    json.Array(left_values) ->
      case right {
        json.Array(right_values) ->
          json_value_lists_equal(left_values, right_values)
        _ -> False
      }
    json.Object(left_fields) ->
      case right {
        json.Object(right_fields) ->
          json_object_fields_equal(
            json.canonicalize(json.Object(left_fields)),
            json.canonicalize(json.Object(right_fields)),
          )
        _ -> False
      }
  }
}

fn json_value_lists_equal(
  left: List(json.Value),
  right: List(json.Value),
) -> Bool {
  case left {
    [] ->
      case right {
        [] -> True
        _ -> False
      }
    [left_value, ..left_rest] ->
      case right {
        [right_value, ..right_rest] ->
          json_semantically_equal(left_value, right_value)
          && json_value_lists_equal(left_rest, right_rest)
        _ -> False
      }
  }
}

fn json_object_fields_equal(left: json.Value, right: json.Value) -> Bool {
  case left {
    json.Object([]) ->
      case right {
        json.Object([]) -> True
        _ -> False
      }
    json.Object([#(left_key, left_value), ..left_rest]) ->
      case right {
        json.Object([#(right_key, right_value), ..right_rest]) ->
          left_key == right_key
          && json_semantically_equal(left_value, right_value)
          && json_object_fields_equal(
            json.Object(left_rest),
            json.Object(right_rest),
          )
        _ -> False
      }
    _ -> False
  }
}

pub fn json_encode_decode_semantic_round_trip_test() {
  let value =
    json.Object([
      #(
        "z",
        json.Array([
          json.Number(json_number("1E5")),
          json.Number(json_number("0e0")),
        ]),
      ),
      #("a", json.Object([#("nested", json.Number(json_number("1e+5")))])),
    ])
  let assert Ok(encoded) = json.encode(value)
  let assert Ok(decoded) = json.decode(encoded)
  json_semantically_equal(value, decoded) |> should.equal(True)
}

pub fn json_encode_rejects_duplicate_object_key_test() {
  let value = json.Object([#("same", json.Null), #("same", json.Bool(True))])
  json.encode_text(value)
  |> should.equal(gleam.Error(json.EncodeDuplicateKey("same")))
  json.encode(value)
  |> should.equal(gleam.Error(json.EncodeDuplicateKey("same")))
}

pub fn json_surrogate_pair_decodes_to_scalar_test() {
  json.decode(bit_array.from_string("\"\\ud800\\udc00\""))
  |> should.equal(Ok(json.String("\u{10000}")))
}

pub fn json_invalid_surrogate_sequences_are_rejected_test() {
  ["\"\\ud800\"", "\"\\udc00\"", "\"\\ud800\\u0041\"", "\"\\ud800x\""]
  |> list.map(fn(text) { json.decode(bit_array.from_string(text)) })
  |> list.all(fn(result) {
    case result {
      gleam.Error(json.Invalid(_, _)) -> True
      _ -> False
    }
  })
  |> should.equal(True)
}

pub fn json_non_bmp_key_canonicalization_test() {
  let value =
    json.Object([
      #("\u{10000}", json.Number(json_number("2"))),
      #("\u{E000}", json.Number(json_number("1"))),
    ])
  json.encode_text(value)
  |> should.equal(Ok("{\"\u{E000}\":1,\"\u{10000}\":2}"))
}
