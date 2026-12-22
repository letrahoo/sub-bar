package providers

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/letrahoo/sub-bar/server/internal/model"
)

const (
	defaultCommandTimeoutSec = 15
	minCommandTimeoutSec     = 3
	maxCommandTimeoutSec     = 20
	maxCommandStdoutBytes    = 256 << 10 // 256 KiB
	maxCommandStderrBytes    = 4 << 10   // 4 KiB
)

// ============================================================================
// 10. Universal Local Command / Script JSON Probe (Zero Shell Interpolation)
// ============================================================================

type customCommandProvider struct{}

func (p *customCommandProvider) Descriptor() model.ProviderDescriptor {
	return model.ProviderDescriptor{
		ID:                    "custom_command",
		Name:                  "本地命令 / 脚本 (JSON)",
		DefaultBadge:          "CMD",
		DefaultKind:           model.KindBalance,
		SupportsKindSwitch:    true,
		DefaultRefreshSeconds: 300,
		Description:           "运行本机可执行脚本或命令行工具并解析其标准输出 JSON（不经过 Shell，避免命令注入），适合对接任意私有 CLI、本地代理或自定义配额/余额查询。",
		Fields: []model.ProviderFieldSchema{
			{
				Key:         "commandPath",
				Label:       "脚本或命令路径",
				Type:        "text",
				Required:    true,
				Placeholder: "~/scripts/quota.sh 或 /usr/local/bin/my-quota",
				Help:        "支持 ~/ 与绝对路径，目标文件需有可执行权限（chmod +x）",
			},
			{
				Key:         "commandArgs",
				Label:       "启动参数（可选）",
				Type:        "text",
				Placeholder: "--json --profile default",
				Help:        "按空格分隔，支持单双引号；直接传参给目标程序",
			},
			{
				Key:         "commandTimeoutSeconds",
				Label:       "执行超时（秒）",
				Type:        "number",
				Default:     "15",
				Placeholder: "15",
				Help:        "单次拉取超时上限（3–20 秒）",
			},
			{
				Key:     "currency",
				Label:   "默认币种",
				Type:    "select",
				Default: "USD",
				Options: []model.Option{
					{Value: "USD", Label: "美元 (USD $)"},
					{Value: "CNY", Label: "人民币 (CNY ¥)"},
					{Value: "EUR", Label: "欧元 (EUR €)"},
				},
			},
			{
				Key:         "planLabel",
				Label:       "默认套餐标签（可选）",
				Type:        "text",
				Placeholder: "当脚本输出未提供 planLabel 时作为兜底显示",
			},
			{
				Key:     "icon",
				Label:   "图标样式（可选）",
				Type:    "select",
				Default: "",
				Options: []model.Option{
					{Value: "", Label: "自动（优先采用脚本返回）"},
					{Value: "terminal", Label: "命令行 (Terminal)"},
					{Value: "pulse", Label: "波形 (Pulse)"},
					{Value: "layers", Label: "资源包 (Layers)"},
					{Value: "sparkle", Label: "星芒 (Sparkle)"},
					{Value: "hexagon", Label: "节点 (Hexagon)"},
					{Value: "bolt", Label: "闪电 (Bolt)"},
					{Value: "wallet", Label: "余额 (Wallet)"},
					{Value: "globe", Label: "网络 (Globe)"},
				},
			},
			{
				Key:     "accentColor",
				Label:   "强调色（可选）",
				Type:    "select",
				Default: "",
				Options: []model.Option{
					{Value: "", Label: "自动（优先采用脚本返回）"},
					{Value: "amber", Label: "暖金 (Amber)"},
					{Value: "purple", Label: "柔紫 (Purple)"},
					{Value: "blue", Label: "青蓝 (Blue)"},
					{Value: "green", Label: "翠绿 (Green)"},
					{Value: "orange", Label: "陶土橙 (Orange)"},
					{Value: "teal", Label: "青绿 (Teal)"},
					{Value: "red", Label: "珊瑚红 (Red)"},
				},
			},
			{
				Key:         "lowThreshold",
				Label:       "低余额预警阈值（可选）",
				Type:        "number",
				Placeholder: "如 50（余额低于此值触发预警）",
			},
			{
				Key:         "warnPercent",
				Label:       "配额预警百分比（可选，默认 75）",
				Type:        "number",
				Placeholder: "75",
			},
		},
	}
}

type commandOutputPayload struct {
	PlanLabel     string                `json:"planLabel"`
	AccountEmail  string                `json:"accountEmail"`
	Icon          string                `json:"icon"`
	AccentColor   string                `json:"accentColor"`
	PrimaryMetric string                `json:"primaryMetric"`
	Status        string                `json:"status"`
	StatusReason  string                `json:"statusReason"`
	Currency      string                `json:"currency"`
	Balance       *commandBalanceOutput `json:"balance"`
	Windows       []commandWindowOutput `json:"windows"`
	Details       []model.KVDetail      `json:"details"`

	// Optional flat shorthand fields for minimal one-liner scripts
	Available   *float64 `json:"available"`
	Used        *float64 `json:"used"`
	Limit       *float64 `json:"limit"`
	UsedPercent *float64 `json:"usedPercent"`
	ResetsAt    any      `json:"resetsAt"`
}

type commandBalanceOutput struct {
	Currency     string           `json:"currency"`
	Available    *float64         `json:"available"`
	Used         *float64         `json:"used"`
	Limit        *float64         `json:"limit"`
	LowThreshold *float64         `json:"lowThreshold"`
	IsAvailable  *bool            `json:"isAvailable"`
	Details      []model.KVDetail `json:"details"`
}

type commandWindowOutput struct {
	Key           string   `json:"key"`
	Label         string   `json:"label"`
	UsedPercent   *float64 `json:"usedPercent"`
	Used          *float64 `json:"used"`
	Limit         *float64 `json:"limit"`
	UsedDisplay   string   `json:"usedDisplay"`
	ResetsAt      any      `json:"resetsAt"`
	WindowSeconds int64    `json:"windowSeconds"`
}

func (p *customCommandProvider) Fetch(ctx context.Context, cfg model.EntryConfig) (FetchResult, error) {
	execPath, err := resolveExecutableCommandPath(cfg.CommandPath)
	if err != nil {
		return FetchResult{}, err
	}
	args, err := splitCommandArgs(cfg.CommandArgs)
	if err != nil {
		return FetchResult{}, fmt.Errorf("启动参数格式有误: %w", err)
	}

	timeoutSec := cfg.CommandTimeoutSeconds
	if timeoutSec <= 0 {
		timeoutSec = defaultCommandTimeoutSec
	}
	if timeoutSec < minCommandTimeoutSec {
		timeoutSec = minCommandTimeoutSec
	}
	if timeoutSec > maxCommandTimeoutSec {
		timeoutSec = maxCommandTimeoutSec
	}

	cmdCtx, cancel := context.WithTimeout(ctx, time.Duration(timeoutSec)*time.Second)
	defer cancel()

	cmd := exec.CommandContext(cmdCtx, execPath, args...)
	cmd.Dir = filepath.Dir(execPath)
	cmd.Env = buildCommandEnv()
	cmd.WaitDelay = 500 * time.Millisecond

	stdoutBuf := &limitedBuffer{max: maxCommandStdoutBytes}
	stderrBuf := &limitedBuffer{max: maxCommandStderrBytes}
	cmd.Stdout = stdoutBuf
	cmd.Stderr = stderrBuf

	if err := cmd.Run(); err != nil {
		if errors.Is(cmdCtx.Err(), context.DeadlineExceeded) {
			return FetchResult{}, fmt.Errorf("脚本执行超时（超过 %d 秒）", timeoutSec)
		}
		errMsg := truncateErrBody(stderrBuf.Bytes())
		if errMsg != "" {
			return FetchResult{}, fmt.Errorf("脚本执行失败: %s", errMsg)
		}
		return FetchResult{}, fmt.Errorf("脚本执行失败: %w", err)
	}
	if stdoutBuf.truncated {
		return FetchResult{}, fmt.Errorf("脚本标准输出超过上限 (%d KiB)", maxCommandStdoutBytes>>10)
	}

	rawOut := bytes.TrimSpace(stdoutBuf.Bytes())
	if len(rawOut) == 0 {
		return FetchResult{}, errors.New("脚本未输出任何 JSON 内容")
	}

	var payload commandOutputPayload
	dec := json.NewDecoder(bytes.NewReader(rawOut))
	dec.UseNumber()
	if err := dec.Decode(&payload); err != nil {
		return FetchResult{}, fmt.Errorf("脚本输出不是合法 JSON: %w", err)
	}

	return buildCommandFetchResult(cfg, payload)
}

func buildCommandFetchResult(cfg model.EntryConfig, payload commandOutputPayload) (FetchResult, error) {
	defaultCur := strings.ToUpper(coalesceStr(payload.Currency, coalesceStr(cfg.Currency, "USD")))

	// Build quota windows (explicit list or flat shorthand)
	windows := make([]model.QuotaWindow, 0, len(payload.Windows))
	for i, w := range payload.Windows {
		key := strings.TrimSpace(w.Key)
		if key == "" {
			key = fmt.Sprintf("window_%d", i+1)
		}
		label := strings.TrimSpace(w.Label)
		if label == "" {
			label = fmt.Sprintf("窗口 %d", i+1)
		}

		var usedPct float64
		hasPct := false
		if w.UsedPercent != nil {
			usedPct = *w.UsedPercent
			hasPct = true
		} else if w.Used != nil && w.Limit != nil && *w.Limit > 0 {
			usedPct = (*w.Used / *w.Limit) * 100.0
			hasPct = true
		}
		if !hasPct {
			continue
		}

		disp := strings.TrimSpace(w.UsedDisplay)
		if disp == "" && w.Used != nil && w.Limit != nil && *w.Limit > 0 {
			sym := model.CurrencySymbol(defaultCur)
			disp = fmt.Sprintf("%s%s / %s%s", sym, trimFloat(*w.Used), sym, trimFloat(*w.Limit))
		}
		resetsAt := parseFlexibleTime(w.ResetsAt)
		windows = append(windows, makeWindow(key, label, usedPct, resetsAt, w.WindowSeconds, disp))
	}

	// Build balance info (explicit object or flat shorthand)
	var bal *model.BalanceInfo
	if payload.Balance != nil {
		bal = parseCommandBalance(payload.Balance, defaultCur, cfg.LowThreshold)
	} else if payload.Available != nil || (cfg.Kind == model.KindBalance && payload.Used != nil && payload.Limit != nil) {
		bal = parseCommandBalance(&commandBalanceOutput{
			Currency:  defaultCur,
			Available: payload.Available,
			Used:      payload.Used,
			Limit:     payload.Limit,
		}, defaultCur, cfg.LowThreshold)
	}

	// Flat shorthand subscription window if no windows array was supplied
	if len(windows) == 0 && (payload.UsedPercent != nil || (cfg.Kind == model.KindSubscription && payload.Used != nil && payload.Limit != nil && *payload.Limit > 0)) {
		var usedPct float64
		disp := ""
		if payload.UsedPercent != nil {
			usedPct = *payload.UsedPercent
		} else {
			usedPct = (*payload.Used / *payload.Limit) * 100.0
			sym := model.CurrencySymbol(defaultCur)
			disp = fmt.Sprintf("%s%s / %s%s", sym, trimFloat(*payload.Used), sym, trimFloat(*payload.Limit))
		}
		windows = append(windows, makeWindow("quota", "周期额度", usedPct, parseFlexibleTime(payload.ResetsAt), 0, disp))
	}

	details := sanitizeKVDetails(payload.Details)
	explicitPrimary := strings.TrimSpace(payload.PrimaryMetric)

	if len(windows) == 0 && bal == nil && len(details) == 0 && explicitPrimary == "" {
		return FetchResult{}, errors.New("脚本 JSON 缺少有效的 balance、windows 或 details 字段")
	}

	warn := 75.0
	if cfg.WarnPercent != nil && *cfg.WarnPercent > 0 {
		warn = *cfg.WarnPercent
	}

	// Evaluate status from both windows and balance when present, preferring the more severe state.
	var winStatus model.StatusLevel = model.StatusOK
	var winReason, winPrimary string
	hasWinStatus := false
	if len(windows) > 0 {
		evalWins := make([]model.QuotaWindow, 0, len(windows))
		for _, w := range windows {
			if w.Key != "cycle" {
				evalWins = append(evalWins, w)
			}
		}
		if len(evalWins) > 0 {
			winStatus, winReason, winPrimary = evaluateWindowsStatus(evalWins, warn)
			hasWinStatus = true
		}
	}

	var balStatus model.StatusLevel = model.StatusOK
	var balReason, balPrimary string
	hasBalStatus := false
	if bal != nil {
		balStatus, balReason, balPrimary = evaluateBalanceStatus(bal)
		hasBalStatus = true
	}

	status := model.StatusOK
	reason := ""
	if hasWinStatus && hasBalStatus {
		if statusSeverityRank(winStatus) > statusSeverityRank(balStatus) {
			status, reason = winStatus, winReason
		} else if statusSeverityRank(balStatus) > statusSeverityRank(winStatus) {
			status, reason = balStatus, balReason
		} else if cfg.Kind == model.KindSubscription {
			status, reason = winStatus, winReason
		} else {
			status, reason = balStatus, balReason
		}
	} else if hasBalStatus {
		status, reason = balStatus, balReason
	} else if hasWinStatus {
		status, reason = winStatus, winReason
	}

	primary := explicitPrimary
	if primary == "" {
		if cfg.Kind == model.KindBalance && hasBalStatus {
			primary = balPrimary
		} else if cfg.Kind == model.KindSubscription && hasWinStatus {
			primary = winPrimary
		} else if hasBalStatus {
			primary = balPrimary
		} else if hasWinStatus {
			primary = winPrimary
		} else {
			primary = "已同步"
		}
	}

	// Allow script to explicitly override status / statusReason when valid.
	if st, ok := parseExplicitStatus(payload.Status); ok {
		status = st
	}
	if r := strings.TrimSpace(payload.StatusReason); r != "" {
		reason = r
	}

	return FetchResult{
		PlanLabel:     coalesceStr(payload.PlanLabel, coalesceStr(cfg.PlanLabel, "CLI")),
		AccountEmail:  strings.TrimSpace(payload.AccountEmail),
		Icon:          sanitizeIconToken(coalesceStr(cfg.Icon, payload.Icon)),
		AccentColor:   sanitizeAccentColor(coalesceStr(cfg.AccentColor, payload.AccentColor)),
		PrimaryMetric: primary,
		Status:        status,
		StatusReason:  reason,
		Windows:       windows,
		Balance:       bal,
		Details:       details,
	}, nil
}

func sanitizeIconToken(raw string) string {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" || len(s) > 24 {
		return ""
	}
	for _, r := range s {
		if !((r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '_' || r == '-') {
			return ""
		}
	}
	return s
}

func sanitizeAccentColor(raw string) string {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" {
		return ""
	}
	switch s {
	case "amber", "gold", "purple", "violet", "blue", "cyan", "green", "emerald", "orange", "teal", "red", "coral", "slate":
		return s
	}
	if len(s) == 7 && s[0] == '#' {
		for _, r := range s[1:] {
			if !((r >= '0' && r <= '9') || (r >= 'a' && r <= 'f')) {
				return ""
			}
		}
		return s
	}
	return ""
}

func parseCommandBalance(in *commandBalanceOutput, defaultCur string, fallbackLow *float64) *model.BalanceInfo {
	if in == nil {
		return nil
	}
	var avail float64
	hasAvail := false
	if in.Available != nil {
		avail = round2(*in.Available)
		hasAvail = true
	} else if in.Used != nil && in.Limit != nil {
		avail = round2(*in.Limit - *in.Used)
		hasAvail = true
	}
	if !hasAvail {
		return nil
	}

	cur := strings.ToUpper(coalesceStr(in.Currency, defaultCur))
	sym := model.CurrencySymbol(cur)

	var usedPtr, limitPtr *float64
	if in.Used != nil {
		v := round2(*in.Used)
		usedPtr = &v
	}
	if in.Limit != nil {
		v := round2(*in.Limit)
		limitPtr = &v
	}
	low := in.LowThreshold
	if low == nil {
		low = fallbackLow
	}

	details := sanitizeKVDetails(in.Details)
	if len(details) == 0 {
		if limitPtr != nil {
			details = append(details, model.KVDetail{Label: "总额度", Value: fmt.Sprintf("%s%.2f", sym, *limitPtr)})
		}
		if usedPtr != nil {
			details = append(details, model.KVDetail{Label: "已消耗", Value: fmt.Sprintf("%s%.2f", sym, *usedPtr)})
		}
	}

	return &model.BalanceInfo{
		Currency:     cur,
		Symbol:       sym,
		Available:    avail,
		Used:         usedPtr,
		Limit:        limitPtr,
		LowThreshold: low,
		IsAvailable:  in.IsAvailable,
		Details:      details,
	}
}

func sanitizeKVDetails(in []model.KVDetail) []model.KVDetail {
	if len(in) == 0 {
		return nil
	}
	out := make([]model.KVDetail, 0, len(in))
	for _, d := range in {
		l := strings.TrimSpace(d.Label)
		v := strings.TrimSpace(d.Value)
		if l == "" || v == "" {
			continue
		}
		out = append(out, model.KVDetail{Label: l, Value: v})
	}
	if len(out) == 0 {
		return nil
	}
	return out
}

func statusSeverityRank(st model.StatusLevel) int {
	switch st {
	case model.StatusCritical, model.StatusError:
		return 2
	case model.StatusWarning, model.StatusStale:
		return 1
	default:
		return 0
	}
}

func parseExplicitStatus(raw string) (model.StatusLevel, bool) {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "ok":
		return model.StatusOK, true
	case "warning":
		return model.StatusWarning, true
	case "critical":
		return model.StatusCritical, true
	case "error":
		return model.StatusError, true
	default:
		return "", false
	}
}

func resolveExecutableCommandPath(raw string) (string, error) {
	p := strings.TrimSpace(raw)
	if p == "" {
		return "", errors.New("未填写脚本或命令路径")
	}
	if strings.ContainsRune(p, '\x00') {
		return "", errors.New("脚本路径包含非法字符")
	}
	if p == "~" || strings.HasPrefix(p, "~/") {
		home, err := os.UserHomeDir()
		if err != nil || home == "" {
			return "", errors.New("无法解析用户主目录")
		}
		if p == "~" {
			p = home
		} else {
			p = filepath.Join(home, p[2:])
		}
	}
	if !filepath.IsAbs(p) {
		return "", errors.New("为保证执行安全，脚本或命令路径必须为绝对路径或 ~/ 开头")
	}
	clean := filepath.Clean(p)
	info, err := os.Stat(clean)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return "", fmt.Errorf("脚本或命令不存在: %s", clean)
		}
		return "", fmt.Errorf("读取脚本路径失败: %w", err)
	}
	if info.IsDir() {
		return "", fmt.Errorf("目标路径是目录而非可执行文件: %s", clean)
	}
	if runtime.GOOS != "windows" && info.Mode().Perm()&0o111 == 0 {
		return "", fmt.Errorf("脚本缺少可执行权限，请先运行 chmod +x %s", clean)
	}
	return clean, nil
}

// splitCommandArgs tokenizes whitespace-separated CLI arguments with single/double quote support
// without invoking any shell.
func splitCommandArgs(raw string) ([]string, error) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return nil, nil
	}
	var args []string
	var cur strings.Builder
	inToken := false
	var quote rune

	runes := []rune(s)
	for i := 0; i < len(runes); i++ {
		ch := runes[i]
		if quote != 0 {
			if ch == quote {
				quote = 0
				continue
			}
			if quote == '"' && ch == '\\' && i+1 < len(runes) {
				next := runes[i+1]
				if next == '"' || next == '\\' {
					cur.WriteRune(next)
					i++
					continue
				}
			}
			cur.WriteRune(ch)
			continue
		}

		switch ch {
		case '\'', '"':
			quote = ch
			inToken = true
		case '\\':
			if i+1 >= len(runes) {
				return nil, errors.New("结尾存在未闭合的转义符")
			}
			i++
			cur.WriteRune(runes[i])
			inToken = true
		case ' ', '\t', '\n', '\r':
			if inToken {
				args = append(args, cur.String())
				cur.Reset()
				inToken = false
			}
		default:
			cur.WriteRune(ch)
			inToken = true
		}
	}
	if quote != 0 {
		return nil, errors.New("参数存在未闭合的引号")
	}
	if inToken {
		args = append(args, cur.String())
	}
	return args, nil
}

func buildCommandEnv() []string {
	env := os.Environ()
	var extras []string
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		extras = append(extras, filepath.Join(home, ".local", "bin"))
	}
	extras = append(extras, "/opt/homebrew/bin", "/usr/local/bin")

	pathIdx := -1
	existingPath := ""
	for i, kv := range env {
		if strings.HasPrefix(kv, "PATH=") {
			pathIdx = i
			existingPath = strings.TrimPrefix(kv, "PATH=")
			break
		}
	}
	seen := make(map[string]bool)
	var merged []string
	for _, seg := range filepath.SplitList(existingPath) {
		if seg != "" && !seen[seg] {
			seen[seg] = true
			merged = append(merged, seg)
		}
	}
	for _, extra := range extras {
		if extra != "" && !seen[extra] {
			seen[extra] = true
			merged = append(merged, extra)
		}
	}
	newPath := "PATH=" + strings.Join(merged, string(os.PathListSeparator))
	if pathIdx >= 0 {
		env[pathIdx] = newPath
	} else {
		env = append(env, newPath)
	}
	return env
}

type limitedBuffer struct {
	buf       bytes.Buffer
	max       int
	truncated bool
}

func (l *limitedBuffer) Write(p []byte) (int, error) {
	rem := l.max - l.buf.Len()
	if rem <= 0 {
		l.truncated = true
		return len(p), nil
	}
	if len(p) > rem {
		_, _ = l.buf.Write(p[:rem])
		l.truncated = true
		return len(p), nil
	}
	return l.buf.Write(p)
}

func (l *limitedBuffer) Bytes() []byte {
	return l.buf.Bytes()
}
