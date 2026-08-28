// Generated test vectors shared by the digest and JSON tests.

import gleam/bit_array

pub type JsonInput {
  Json(String)
  Hex(String)
}

pub type JsonExpected {
  Ok(String)
  Error(String)
}

pub type JsonVector {
  JsonVector(name: String, input: JsonInput, expected: JsonExpected)
}

pub fn digest_vectors() -> List(#(String, BitArray, String)) {
  [
    #(
      "empty",
      bit_array.from_string(""),
      "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    ),
    #(
      "abc",
      bit_array.from_string("abc"),
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    ),
    #(
      "55",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
    ),
    #(
      "56",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a",
    ),
    #(
      "63",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34",
    ),
    #(
      "64",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
    ),
    #(
      "65",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0",
    ),
    #(
      "1000",
      bit_array.from_string(
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      ),
      "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3",
    ),
  ]
}

pub fn json_vectors() -> List(JsonVector) {
  [
    JsonVector("null", Json("null"), Ok("null")),
    JsonVector("bool-true", Json("true"), Ok("true")),
    JsonVector("bool-false", Json("false"), Ok("false")),
    JsonVector("number-negative", Json("-12.5e+2"), Ok("-12.5e+2")),
    JsonVector(
      "string-escaped",
      Json("\"control \\u0001 quote \\\" slash \\\\ Unicode あ\""),
      Ok("\"control \\u0001 quote \\\" slash \\\\ Unicode あ\""),
    ),
    JsonVector("array", Json("[null,7,false]"), Ok("[null,7,false]")),
    JsonVector(
      "object",
      Json("{\"b\":2,\"a\":\"あ\"}"),
      Ok("{\"a\":\"あ\",\"b\":2}"),
    ),
    JsonVector(
      "object-canonical",
      Json("{\"b\":2,\"a\":\"quote \\\" slash \\\\ newline \\n あ\"}"),
      Ok("{\"a\":\"quote \\\" slash \\\\ newline \\n あ\",\"b\":2}"),
    ),
    JsonVector(
      "duplicate-key",
      Json("{\"a\":1,\"a\":2}"),
      Error("duplicate-key"),
    ),
    JsonVector("invalid-utf8-leading", Hex("ff"), Error("invalid-utf8")),
    JsonVector(
      "invalid-utf8-continuation",
      Hex("228034"),
      Error("invalid-utf8"),
    ),
    JsonVector("invalid-utf8-truncated", Hex("22e28222"), Error("invalid-utf8")),
    JsonVector("invalid-utf8-overlong", Hex("22c08022"), Error("invalid-utf8")),
    JsonVector(
      "invalid-utf8-surrogate",
      Hex("22eda08022"),
      Error("invalid-utf8"),
    ),
    JsonVector(
      "invalid-utf8-too-large",
      Hex("22f490808022"),
      Error("invalid-utf8"),
    ),
    JsonVector("trailing-token", Json("true false"), Error("trailing")),
    JsonVector("leading-zero", Json("01"), Error("trailing")),
    JsonVector("invalid-fraction", Json("1."), Error("invalid")),
    JsonVector("invalid-exponent", Json("1e"), Error("invalid")),
    JsonVector("invalid-empty-sign", Json("-"), Error("invalid")),
    JsonVector("number-lower-e", Json("1e5"), Ok("1e5")),
    JsonVector("number-upper-e", Json("1E5"), Ok("1E5")),
    JsonVector("number-zero-exp", Json("0e0"), Ok("0e0")),
    JsonVector("number-positive-exp", Json("1e+5"), Ok("1e+5")),
    JsonVector("number-negative-exp", Json("1e-5"), Ok("1e-5")),
    JsonVector("surrogate-high", Json("\"\\ud800\""), Error("invalid")),
    JsonVector("surrogate-low", Json("\"\\udfff\""), Error("invalid")),
    JsonVector("surrogate-pair", Json("\"\\ud800\\udc00\""), Ok("\"𐀀\"")),
    JsonVector(
      "escaped-duplicate-key",
      Json("{\"a\":1,\"\\u0061\":2}"),
      Error("duplicate-key"),
    ),
    JsonVector(
      "nested-object",
      Json("{\"z\":{\"b\":2,\"a\":1},\"a\":{\"d\":{\"y\":2,\"x\":1},\"c\":3}}"),
      Ok("{\"a\":{\"c\":3,\"d\":{\"x\":1,\"y\":2}},\"z\":{\"a\":1,\"b\":2}}"),
    ),
    JsonVector(
      "object-permutation-a",
      Json("{\"b\":2,\"a\":1,\"nested\":{\"d\":4,\"c\":3}}"),
      Ok("{\"a\":1,\"b\":2,\"nested\":{\"c\":3,\"d\":4}}"),
    ),
    JsonVector(
      "object-permutation-b",
      Json("{\"nested\":{\"c\":3,\"d\":4},\"a\":1,\"b\":2}"),
      Ok("{\"a\":1,\"b\":2,\"nested\":{\"c\":3,\"d\":4}}"),
    ),
    JsonVector("array-permutation-a", Json("[1,2,3]"), Ok("[1,2,3]")),
    JsonVector("array-permutation-b", Json("[3,2,1]"), Ok("[3,2,1]")),
    JsonVector("unicode-letter", Json("\"\\u0041\""), Ok("\"A\"")),
  ]
}
