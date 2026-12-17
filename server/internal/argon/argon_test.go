package argon

import "testing"

func TestHashVerify(t *testing.T) {
	h, err := Hash("rahasia123", Fast)
	if err != nil {
		t.Fatal(err)
	}
	if ok, _ := Verify("rahasia123", h); !ok {
		t.Error("right password rejected")
	}
	if ok, _ := Verify("rahasia124", h); ok {
		t.Error("wrong password accepted")
	}
	h2, _ := Hash("rahasia123", Fast)
	if h == h2 {
		t.Error("two hashes of one password must differ (salt)")
	}
	if _, err := Verify("x", "plaintext"); err == nil {
		t.Error("garbage hash accepted")
	}
}
