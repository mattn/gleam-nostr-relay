//// NIP-42 client authentication and NIP-59 gift wrap visibility.

import gleam/bit_array
import gleam/crypto
import gleam/int
import gleam/list
import gleam/string
import nostr_relay/event.{type Event}

pub const auth_kind = 22_242

/// AUTH events must be created within this many seconds of now.
pub const max_clock_skew = 600

/// A fresh random challenge for a connection.
pub fn challenge() -> String {
  crypto.strong_random_bytes(16)
  |> bit_array.base16_encode
  |> string.lowercase
}

/// The host part of a relay URL, compared loosely: scheme, path, trailing
/// slashes and case are ignored.
pub fn relay_host(url: String) -> String {
  let url = string.lowercase(string.trim(url))
  let rest = case string.split_once(url, "://") {
    Ok(#(_, rest)) -> rest
    Error(Nil) -> url
  }
  case string.split_once(rest, "/") {
    Ok(#(host, _)) -> host
    Error(Nil) -> rest
  }
}

/// Check a kind 22242 AUTH event against the connection's challenge and the
/// host the client connected to ("" accepts any relay tag).
/// The error message is suitable for an `OK` response.
pub fn verify(
  ev: Event,
  challenge: String,
  host: String,
  now: Int,
) -> Result(Nil, String) {
  case ev.kind == auth_kind {
    False -> Error("invalid: auth event kind must be 22242")
    True ->
      case int.absolute_value(now - ev.created_at) <= max_clock_skew {
        False -> Error("invalid: auth event created_at is out of range")
        True ->
          case has_tag_value(ev, "challenge", fn(v) { v == challenge }) {
            False -> Error("auth-required: challenge does not match")
            True ->
              case
                has_tag_value(ev, "relay", fn(v) {
                  host == "" || relay_host(v) == host
                })
              {
                False -> Error("auth-required: relay does not match")
                True -> event.validate(ev)
              }
          }
      }
  }
}

fn has_tag_value(ev: Event, name: String, pred: fn(String) -> Bool) -> Bool {
  list.any(ev.tags, fn(tag) {
    case tag {
      [n, v, ..] -> n == name && pred(v)
      _ -> False
    }
  })
}

pub fn is_gift_wrap(kind: Int) -> Bool {
  kind == 1059 || kind == 21_059
}

/// The pubkeys an event is addressed to (its `p` tags).
pub fn recipients(ev: Event) -> List(String) {
  list.filter_map(ev.tags, fn(tag) {
    case tag {
      ["p", pubkey, ..] -> Ok(pubkey)
      _ -> Error(Nil)
    }
  })
}

/// Gift wraps are only served to their authenticated recipients.
pub fn visible(ev: Event, authed: List(String)) -> Bool {
  !is_gift_wrap(ev.kind) || list.any(recipients(ev), list.contains(authed, _))
}
