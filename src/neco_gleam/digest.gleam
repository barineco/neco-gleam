import gleam/bit_array
import gleam/int
import gleam/list
import gleam/string

pub opaque type Digest {
  Digest(bytes: BitArray)
}

pub type Failure {
  InvalidBitSize(bits: Int)
}

/// Computes SHA-256 for byte-aligned input, returning `InvalidBitSize` when
/// the input ends between byte boundaries.
pub fn sha256(bytes: BitArray) -> Result(Digest, Failure) {
  let bits = bit_array.bit_size(bytes)
  case bits % 8 {
    0 -> {
      let padded = pad(bytes)
      let state = process_blocks(padded, initial(), 0)
      Ok(Digest(words_to_bit_array(state)))
    }
    _ -> Error(InvalidBitSize(bits))
  }
}

/// Returns the digest as 64 lowercase hexadecimal characters.
pub fn to_hex(digest: Digest) -> String {
  bytes_from_bit_array(digest.bytes)
  |> list.map(byte_to_hex)
  |> string.concat
}

/// Returns the 32 digest bytes.
pub fn to_bit_array(digest: Digest) -> BitArray {
  digest.bytes
}

fn u32(value: Int) -> Int {
  int.bitwise_and(value, 0xFFFFFFFF)
}

fn bytes_from_bit_array(bytes: BitArray) -> List(Int) {
  bytes_from_bit_array_loop(bytes, 0, bit_array.byte_size(bytes), [])
}

fn bytes_from_bit_array_loop(
  bytes: BitArray,
  index: Int,
  size: Int,
  acc: List(Int),
) -> List(Int) {
  case index == size {
    True -> list.reverse(acc)
    False -> {
      let assert Ok(slice) = bit_array.slice(bytes, index, 1)
      let assert <<b:8>> = slice
      bytes_from_bit_array_loop(bytes, index + 1, size, [b, ..acc])
    }
  }
}

fn byte_to_hex(byte: Int) -> String {
  let high = byte / 16
  let low = byte % 16
  let digits = "0123456789abcdef"
  string.slice(digits, high, 1) <> string.slice(digits, low, 1)
}

fn words_to_bit_array(words: List(Int)) -> BitArray {
  words
  |> list.map(word_to_bytes)
  |> bit_array.concat
}

fn word_to_bytes(word: Int) -> BitArray {
  let b0 = int.bitwise_and(int.bitwise_shift_right(word, 24), 0xFF)
  let b1 = int.bitwise_and(int.bitwise_shift_right(word, 16), 0xFF)
  let b2 = int.bitwise_and(int.bitwise_shift_right(word, 8), 0xFF)
  let b3 = int.bitwise_and(word, 0xFF)
  <<b0:8, b1:8, b2:8, b3:8>>
}

fn initial() -> List(Int) {
  [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c,
    0x1f83d9ab, 0x5be0cd19,
  ]
}

fn constants() -> List(Int) {
  [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ]
}

fn rotr(value: Int, amount: Int) -> Int {
  let right = int.bitwise_shift_right(value, amount)
  let left = u32(int.bitwise_shift_left(value, 32 - amount))
  u32(int.bitwise_or(right, left))
}

fn ch(x: Int, y: Int, z: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_and(x, y),
    int.bitwise_and(int.bitwise_not(x), z),
  )
}

fn maj(x: Int, y: Int, z: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_exclusive_or(int.bitwise_and(x, y), int.bitwise_and(x, z)),
    int.bitwise_and(y, z),
  )
}

fn sigma0(x: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_exclusive_or(rotr(x, 2), rotr(x, 13)),
    rotr(x, 22),
  )
}

fn sigma1(x: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_exclusive_or(rotr(x, 6), rotr(x, 11)),
    rotr(x, 25),
  )
}

fn gamma0(x: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_exclusive_or(rotr(x, 7), rotr(x, 18)),
    int.bitwise_shift_right(x, 3),
  )
}

fn gamma1(x: Int) -> Int {
  int.bitwise_exclusive_or(
    int.bitwise_exclusive_or(rotr(x, 17), rotr(x, 19)),
    int.bitwise_shift_right(x, 10),
  )
}

fn list_get(items: List(Int), index: Int) -> Int {
  case index, items {
    0, [first, ..] -> first
    _, [_, ..rest] -> list_get(rest, index - 1)
    _, _ -> 0
  }
}

fn word_at(block: BitArray, index: Int) -> Int {
  let offset = index * 4
  let assert Ok(slice) = bit_array.slice(block, offset, 4)
  let assert <<b0:8, b1:8, b2:8, b3:8>> = slice
  u32(b0 * 0x1000000 + b1 * 0x10000 + b2 * 0x100 + b3)
}

fn schedule(block: BitArray) -> List(Int) {
  let initial_words =
    list.index_map(list.repeat(Nil, 16), fn(_, i) { word_at(block, i) })
  schedule_extend(initial_words, 16)
}

fn schedule_extend(words: List(Int), index: Int) -> List(Int) {
  case index {
    64 -> words
    _ -> {
      let w2 = list_get(words, index - 2)
      let w7 = list_get(words, index - 7)
      let w15 = list_get(words, index - 15)
      let w16 = list_get(words, index - 16)
      let next = u32(gamma1(w2) + w7 + gamma0(w15) + w16)
      schedule_extend(list.append(words, [next]), index + 1)
    }
  }
}

fn rounds(words: List(Int), index: Int, state: List(Int)) -> List(Int) {
  case index {
    64 -> state
    _ -> {
      let a = list_get(state, 0)
      let b = list_get(state, 1)
      let c = list_get(state, 2)
      let d = list_get(state, 3)
      let e = list_get(state, 4)
      let f = list_get(state, 5)
      let g = list_get(state, 6)
      let h = list_get(state, 7)
      let t1 =
        u32(
          h
          + sigma1(e)
          + ch(e, f, g)
          + list_get(constants(), index)
          + list_get(words, index),
        )
      let t2 = u32(sigma0(a) + maj(a, b, c))
      rounds(words, index + 1, [
        u32(t1 + t2),
        a,
        b,
        c,
        u32(d + t1),
        e,
        f,
        g,
      ])
    }
  }
}

fn zip_with_add(left: List(Int), right: List(Int)) -> List(Int) {
  case left, right {
    [l, ..ls], [r, ..rs] -> [u32(l + r), ..zip_with_add(ls, rs)]
    _, _ -> []
  }
}

fn compress(state: List(Int), words: List(Int)) -> List(Int) {
  zip_with_add(state, rounds(words, 0, state))
}

fn process_blocks(
  padded: BitArray,
  state: List(Int),
  offset: Int,
) -> List(Int) {
  case offset >= bit_array.byte_size(padded) {
    True -> state
    False -> {
      let assert Ok(block) = bit_array.slice(padded, offset, 64)
      let words = schedule(block)
      let new_state = compress(state, words)
      process_blocks(padded, new_state, offset + 64)
    }
  }
}

fn pad(bytes: BitArray) -> BitArray {
  let byte_size = bit_array.byte_size(bytes)
  let bit_length = byte_size * 8
  let with_one = bit_array.concat([bytes, <<0x80:8>>])
  let zero_count = { 56 + 64 - { byte_size + 1 } % 64 } % 64
  let zeros =
    list.repeat(<<0:8>>, zero_count)
    |> bit_array.concat
  let length_bytes =
    list.index_map(list.repeat(Nil, 8), fn(_, i) {
      let shift = { 7 - i } * 8
      <<int.bitwise_and(int.bitwise_shift_right(bit_length, shift), 0xFF):8>>
    })
    |> bit_array.concat
  bit_array.concat([with_one, zeros, length_bytes])
}
