import gleam/json
import gleam/option.{Some}
import nostr_relay/auth
import nostr_relay/event.{type Event, Event}
import nostr_relay/filter
import nostr_relay/store

// Signed kind 22242 event with relay "wss://Relay.Example.com/" and
// challenge "deadbeef".
const auth_event =
  "{\"kind\":22242,\"id\":\"634fb96808ece46ae61c6d79762a751bf5fb45a2591e3fdc7d8b26639cd16a89\",\"pubkey\":\"df9c9725d8eb26794d62c20e34c70e33d0dce6ecbb2462c0d947a41d29fde284\",\"created_at\":1700000000,\"tags\":[[\"relay\",\"wss://Relay.Example.com/\"],[\"challenge\",\"deadbeef\"]],\"content\":\"\",\"sig\":\"7c4ed85bbf4ee54d87ec3f3be8d841219c0f3fb202ac12a1aed3b8a3570b20093346154f9080cee237f7343941c62b5290f10f30cc01c192ea81055666086f52\"}"

fn parse(s: String) -> Event {
  let assert Ok(ev) = json.parse(s, event.decoder())
  ev
}

pub fn relay_host_test() {
  assert auth.relay_host("wss://Relay.Example.com/") == "relay.example.com"
  assert auth.relay_host("ws://localhost:8080/path") == "localhost:8080"
  assert auth.relay_host("relay.example.com") == "relay.example.com"
}

pub fn challenge_test() {
  let c = auth.challenge()
  assert event.is_lower_hex(c, 32)
  assert c != auth.challenge()
}

pub fn verify_ok_test() {
  let ev = parse(auth_event)
  assert auth.verify(ev, "deadbeef", "relay.example.com", 1_700_000_000)
    == Ok(Nil)
  assert auth.verify(ev, "deadbeef", "relay.example.com", 1_700_000_600)
    == Ok(Nil)
  assert auth.verify(ev, "deadbeef", "", 1_700_000_000) == Ok(Nil)
}

pub fn verify_rejects_test() {
  let ev = parse(auth_event)
  assert auth.verify(ev, "other", "relay.example.com", 1_700_000_000)
    == Error("auth-required: challenge does not match")
  assert auth.verify(ev, "deadbeef", "evil.example.com", 1_700_000_000)
    == Error("auth-required: relay does not match")
  assert auth.verify(ev, "deadbeef", "relay.example.com", 1_700_000_601)
    == Error("invalid: auth event created_at is out of range")
  assert auth.verify(
      Event(..ev, kind: 1),
      "deadbeef",
      "relay.example.com",
      1_700_000_000,
    )
    == Error("invalid: auth event kind must be 22242")
  assert auth.verify(
      Event(..ev, content: "x"),
      "deadbeef",
      "relay.example.com",
      1_700_000_000,
    )
    == Error("invalid: event id does not match")
}

pub fn gift_wrap_visibility_test() {
  let ev = parse(auth_event)
  let wrap = Event(..ev, kind: 1059, tags: [["p", "aa"], ["p", "bb"]])
  assert !auth.visible(wrap, [])
  assert !auth.visible(wrap, ["cc"])
  assert auth.visible(wrap, ["cc", "bb"])
  assert !auth.visible(Event(..wrap, kind: 21_059), ["cc"])
  assert auth.visible(Event(..wrap, kind: 1), [])
  assert auth.recipients(wrap) == ["aa", "bb"]
}

pub fn may_match_gift_wrap_test() {
  let f = filter.empty()
  assert store.may_match_gift_wrap(f)
  assert store.may_match_gift_wrap(filter.Filter(..f, kinds: Some([1, 1059])))
  assert store.may_match_gift_wrap(filter.Filter(..f, kinds: Some([21_059])))
  assert !store.may_match_gift_wrap(filter.Filter(..f, kinds: Some([1, 4])))
  assert !store.may_match_gift_wrap(filter.Filter(..f, kinds: Some([])))
}
