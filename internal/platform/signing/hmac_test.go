package signing

import "testing"

func TestSignAndVerify(t *testing.T) {
	body := []byte(`{"event_id":"evt_1","status":"succeeded"}`)
	sig := Sign("webhook-secret", body)
	if len(sig) < len(prefix)+10 {
		t.Fatalf("unexpected signature: %q", sig)
	}
	if !Verify("webhook-secret", body, sig) {
		t.Fatal("valid signature was rejected")
	}
	if Verify("webhook-secret", append(body, ' '), sig) {
		t.Fatal("signature must cover raw body bytes")
	}
	if Verify("other-secret", body, sig) {
		t.Fatal("wrong secret was accepted")
	}
	if Verify("webhook-secret", body, "") || Verify("", body, sig) {
		t.Fatal("empty inputs must not verify")
	}
}
