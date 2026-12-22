package providers

import (
	"context"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/letrahoo/sub-bar/server/internal/model"
)

func writeTempExecScript(t *testing.T, name, body string, mode os.FileMode) string {
	t.Helper()
	p := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(p, []byte(body), mode); err != nil {
		t.Fatalf("write script %s: %v", name, err)
	}
	return p
}

func TestCustomCommandProvider_RichBalanceAndWindows(t *testing.T) {
	resetMs := time.Now().Add(72 * time.Hour).UTC().UnixMilli()
	script := writeTempExecScript(t, "quota.sh", `#!/bin/sh
cat <<'EOF'
{
  "planLabel": "Pro Plan",
  "accountEmail": "dev@example.com",
  "icon": "pulse",
  "accentColor": "amber",
  "currency": "USD",
  "balance": {
    "currency": "USD",
    "available": 120.5,
    "used": 29.5,
    "limit": 150,
    "details": [
      {"label": "已用", "value": "$29.50"},
      {"label": "扩展额度", "value": "$0.00"}
    ]
  },
  "windows": [
    {
      "key": "monthly",
      "label": "本月基础额度",
      "used": 29.5,
      "limit": 150,
      "usedDisplay": "$29.50 / $150.00",
      "resetsAt": `+formatInt64(resetMs)+`,
      "windowSeconds": 2592000
    }
  ]
}
EOF
`, 0o755)

	p := &customCommandProvider{}

	// 1. Balance mode: primary metric displays available amount, while windows are preserved.
	balRes, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindBalance,
		CommandPath: script,
	})
	if err != nil {
		t.Fatalf("Fetch(balance) failed: %v", err)
	}
	if balRes.Status != model.StatusOK {
		t.Fatalf("expected status ok, got %s (%s)", balRes.Status, balRes.StatusReason)
	}
	if balRes.PrimaryMetric != "$120.50" {
		t.Fatalf("expected primaryMetric $120.50, got %q", balRes.PrimaryMetric)
	}
	if balRes.PlanLabel != "Pro Plan" || balRes.AccountEmail != "dev@example.com" {
		t.Fatalf("unexpected metadata: plan=%q email=%q", balRes.PlanLabel, balRes.AccountEmail)
	}
	if balRes.Icon != "pulse" || balRes.AccentColor != "amber" {
		t.Fatalf("expected icon=pulse accentColor=amber, got icon=%q accent=%q", balRes.Icon, balRes.AccentColor)
	}
	if balRes.Balance == nil || balRes.Balance.Available != 120.5 || balRes.Balance.Limit == nil || *balRes.Balance.Limit != 150 {
		t.Fatalf("unexpected balance: %+v", balRes.Balance)
	}
	if len(balRes.Balance.Details) != 2 || balRes.Balance.Details[1].Label != "扩展额度" {
		t.Fatalf("unexpected balance details: %+v", balRes.Balance.Details)
	}
	if len(balRes.Windows) != 1 || balRes.Windows[0].UsedDisplay != "$29.50 / $150.00" || balRes.Windows[0].ResetsAt == nil {
		t.Fatalf("unexpected windows: %+v", balRes.Windows)
	}

	// 2. Subscription mode: primary metric switches to window remaining percent, balance still preserved.
	subRes, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindSubscription,
		CommandPath: script,
	})
	if err != nil {
		t.Fatalf("Fetch(subscription) failed: %v", err)
	}
	if subRes.PrimaryMetric != "剩余 80%" {
		t.Fatalf("expected primaryMetric 剩余 80%%, got %q", subRes.PrimaryMetric)
	}
	if subRes.Balance == nil || subRes.Balance.Available != 120.5 {
		t.Fatalf("expected balance preserved in subscription mode, got %+v", subRes.Balance)
	}
}

func TestCustomCommandProvider_ArgsPassedLiterallyWithoutShell(t *testing.T) {
	marker := filepath.Join(t.TempDir(), "should-not-exist")
	script := writeTempExecScript(t, "args.sh", `#!/bin/sh
printf '{"planLabel":"%s","available":42.5,"details":[{"label":"arg2","value":"%s"}]}' "$1" "$2"
`, 0o755)

	p := &customCommandProvider{}
	res, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindBalance,
		CommandPath: script,
		CommandArgs: `"My Plan" 'safe;touch ` + marker + `'`,
	})
	if err != nil {
		t.Fatalf("Fetch failed: %v", err)
	}
	if res.PlanLabel != "My Plan" {
		t.Fatalf("expected planLabel 'My Plan', got %q", res.PlanLabel)
	}
	if len(res.Details) != 1 || !strings.Contains(res.Details[0].Value, ";touch ") {
		t.Fatalf("expected literal second argument, got %+v", res.Details)
	}
	if _, err := os.Stat(marker); !os.IsNotExist(err) {
		t.Fatalf("shell metacharacter must not be executed")
	}
}

func TestCustomCommandProvider_ShorthandAndThresholds(t *testing.T) {
	low := 10.0
	balScript := writeTempExecScript(t, "bal.sh", `#!/bin/sh
echo '{"available": 8.5, "currency": "CNY"}'
`, 0o755)

	p := &customCommandProvider{}
	res, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:     "custom_command",
		Kind:         model.KindBalance,
		CommandPath:  balScript,
		LowThreshold: &low,
	})
	if err != nil {
		t.Fatalf("Fetch failed: %v", err)
	}
	if res.Status != model.StatusWarning || res.PrimaryMetric != "¥8.50" {
		t.Fatalf("expected warning ¥8.50, got status=%s metric=%q", res.Status, res.PrimaryMetric)
	}

	warn := 80.0
	subScript := writeTempExecScript(t, "sub.sh", `#!/bin/sh
echo '{"used": 85, "limit": 100}'
`, 0o755)
	subRes, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindSubscription,
		CommandPath: subScript,
		WarnPercent: &warn,
	})
	if err != nil {
		t.Fatalf("Fetch failed: %v", err)
	}
	if subRes.Status != model.StatusWarning || len(subRes.Windows) != 1 || subRes.Windows[0].UsedPercent != 85 {
		t.Fatalf("expected warning at 85%%, got %+v", subRes)
	}

	overrideScript := writeTempExecScript(t, "override.sh", `#!/bin/sh
echo '{"available": 500, "status": "critical", "statusReason": "手动告警", "primaryMetric": "自定义值"}'
`, 0o755)
	ovRes, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindBalance,
		CommandPath: overrideScript,
	})
	if err != nil {
		t.Fatalf("Fetch override failed: %v", err)
	}
	if ovRes.Status != model.StatusCritical || ovRes.StatusReason != "手动告警" || ovRes.PrimaryMetric != "自定义值" {
		t.Fatalf("unexpected override result: %+v", ovRes)
	}

	// Sanitize unsafe icon/accent values from script output
	unsafeScript := writeTempExecScript(t, "unsafe.sh", `#!/bin/sh
echo '{"available": 10, "icon": "bad;script", "accentColor": "red;background:url(x)"}'
`, 0o755)
	unRes, err := p.Fetch(context.Background(), model.EntryConfig{
		Provider:    "custom_command",
		Kind:        model.KindBalance,
		CommandPath: unsafeScript,
	})
	if err != nil {
		t.Fatalf("Fetch unsafe metadata failed: %v", err)
	}
	if unRes.Icon != "" || unRes.AccentColor != "" {
		t.Fatalf("expected unsafe icon/accent stripped, got icon=%q accent=%q", unRes.Icon, unRes.AccentColor)
	}
}

func TestCustomCommandProvider_ErrorCases(t *testing.T) {
	p := &customCommandProvider{}

	// Empty path
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command"}); err == nil {
		t.Fatal("expected error for empty path")
	}

	// Relative path rejected
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: "./quota.sh"}); err == nil {
		t.Fatal("expected error for relative path")
	}

	// Directory rejected
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: t.TempDir()}); err == nil {
		t.Fatal("expected error for directory path")
	}

	// Non-executable file rejected
	nonExec := writeTempExecScript(t, "noexec.sh", "#!/bin/sh\necho '{}'\n", 0o644)
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: nonExec}); err == nil || !strings.Contains(err.Error(), "chmod +x") {
		t.Fatalf("expected chmod +x error, got: %v", err)
	}

	// Non-zero exit code reports stderr
	failScript := writeTempExecScript(t, "fail.sh", "#!/bin/sh\necho 'auth token expired' >&2\nexit 1\n", 0o755)
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: failScript}); err == nil || !strings.Contains(err.Error(), "auth token expired") {
		t.Fatalf("expected stderr in error, got: %v", err)
	}

	// Invalid JSON stdout
	badJSON := writeTempExecScript(t, "bad.sh", "#!/bin/sh\necho 'not-json'\n", 0o755)
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: badJSON}); err == nil || !strings.Contains(err.Error(), "JSON") {
		t.Fatalf("expected JSON parse error, got: %v", err)
	}

	// Empty payload (missing metrics)
	emptyObj := writeTempExecScript(t, "empty.sh", "#!/bin/sh\necho '{}'\n", 0o755)
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: emptyObj}); err == nil {
		t.Fatal("expected error for empty JSON object")
	}

	// Unclosed quote in args
	okScript := writeTempExecScript(t, "ok.sh", "#!/bin/sh\necho '{\"available\": 1}'\n", 0o755)
	if _, err := p.Fetch(context.Background(), model.EntryConfig{Provider: "custom_command", CommandPath: okScript, CommandArgs: `"unclosed`}); err == nil {
		t.Fatal("expected error for unclosed quote")
	}

	// Context timeout cancels hanging script promptly
	slowScript := writeTempExecScript(t, "slow.sh", "#!/bin/sh\nsleep 10\n", 0o755)
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	if _, err := p.Fetch(ctx, model.EntryConfig{Provider: "custom_command", CommandPath: slowScript}); err == nil || !strings.Contains(err.Error(), "超时") {
		t.Fatalf("expected timeout error, got: %v", err)
	}
}

func TestSplitCommandArgs(t *testing.T) {
	args, err := splitCommandArgs(`--mode all --label "hello world" 'single quoted' escaped\ arg`)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	want := []string{"--mode", "all", "--label", "hello world", "single quoted", "escaped arg"}
	if len(args) != len(want) {
		t.Fatalf("len=%d want=%d (%#v)", len(args), len(want), args)
	}
	for i := range want {
		if args[i] != want[i] {
			t.Fatalf("arg[%d]=%q want=%q", i, args[i], want[i])
		}
	}
}

func formatInt64(n int64) string {
	return strconv.FormatInt(n, 10)
}
