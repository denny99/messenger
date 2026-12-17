package providers

import (
	"context"
	"fmt"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"vorschau/pkg/cards"
)

// GitHubConfig: Token aus der Server-Konfiguration (fine-grained, nur lesen: Contents,
// Issues, Pull requests, Metadata). Owners begrenzt die Karten auf diese Konten; leer = alle,
// die das Token sehen darf.
type GitHubConfig struct {
	Token   string   `yaml:"token"`
	Owners  []string `yaml:"owners"`
	APIBase string   `yaml:"api_base"`
}

type GitHub struct {
	cfg  GitHubConfig
	http *http.Client
}

func NewGitHub(cfg GitHubConfig, hc *http.Client) *GitHub {
	if cfg.APIBase == "" {
		cfg.APIBase = "https://api.github.com"
	}
	cfg.APIBase = strings.TrimRight(cfg.APIBase, "/")
	return &GitHub{cfg: cfg, http: hc}
}

func (g *GitHub) Name() string { return "github" }

// /owner/repo/pull/12, /owner/repo/issues/12, /owner/repo/commit/<sha>, jeweils mit Anhängseln
// wie /files oder #issuecomment-….
var ghPath = regexp.MustCompile(`^/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)/(pull|issues|commit)/([0-9]+|[0-9a-fA-F]{7,40})(?:/.*)?$`)

type ghLink struct {
	owner, repo, kind, ref string
}

func (g *GitHub) parse(link string) (ghLink, bool) {
	u, err := url.Parse(link)
	if err != nil || !strings.EqualFold(u.Hostname(), "github.com") {
		return ghLink{}, false
	}
	m := ghPath.FindStringSubmatch(u.Path)
	if m == nil {
		return ghLink{}, false
	}
	l := ghLink{owner: m[1], repo: m[2], kind: m[3], ref: m[4]}
	if l.kind == "commit" && len(l.ref) < 7 {
		return ghLink{}, false
	}
	if l.kind != "commit" && !isNumber(l.ref) {
		return ghLink{}, false
	}
	if len(g.cfg.Owners) > 0 {
		ok := false
		for _, o := range g.cfg.Owners {
			if strings.EqualFold(o, l.owner) {
				ok = true
			}
		}
		if !ok {
			return ghLink{}, false
		}
	}
	return l, true
}

func isNumber(s string) bool {
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return s != ""
}

func (g *GitHub) Matches(link string) bool {
	if g.cfg.Token == "" {
		return false
	}
	_, ok := g.parse(link)
	return ok
}

type ghUser struct {
	Login string `json:"login"`
}

type ghIssue struct {
	Number       int                     `json:"number"`
	Title        string                  `json:"title"`
	State        string                  `json:"state"`
	StateReason  string                  `json:"state_reason"`
	Draft        bool                    `json:"draft"`
	Merged       bool                    `json:"merged"`
	User         ghUser                  `json:"user"`
	Assignees    []ghUser                `json:"assignees"`
	Labels       []struct{ Name string } `json:"labels"`
	Comments     int                     `json:"comments"`
	UpdatedAt    time.Time               `json:"updated_at"`
	Head         *struct{ Ref string }   `json:"head"`
	Base         *struct{ Ref string }   `json:"base"`
	Additions    int                     `json:"additions"`
	Deletions    int                     `json:"deletions"`
	ChangedFiles int                     `json:"changed_files"`
}

type ghCommit struct {
	SHA    string `json:"sha"`
	Commit struct {
		Message string `json:"message"`
		Author  struct {
			Name string    `json:"name"`
			Date time.Time `json:"date"`
		} `json:"author"`
	} `json:"commit"`
	Author *ghUser `json:"author"`
	Stats  struct {
		Additions int `json:"additions"`
		Deletions int `json:"deletions"`
	} `json:"stats"`
	Files []any `json:"files"`
}

func (g *GitHub) get(ctx context.Context, path string, out any) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, g.cfg.APIBase+path, nil)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+g.cfg.Token)
	req.Header.Set("X-GitHub-Api-Version", "2022-11-28")
	err = doJSON(g.http, req, out)
	if he, ok := err.(*HTTPError); ok && he.Status == http.StatusNotFound {
		return ErrNoPreview
	}
	return err
}

func (g *GitHub) Fetch(ctx context.Context, link string) (*Preview, error) {
	l, ok := g.parse(link)
	if !ok {
		return nil, ErrNoPreview
	}
	repo := l.owner + "/" + l.repo
	base := "/repos/" + url.PathEscape(l.owner) + "/" + url.PathEscape(l.repo)
	switch l.kind {
	case "pull":
		var pr ghIssue
		if err := g.get(ctx, base+"/pulls/"+l.ref, &pr); err != nil {
			return nil, err
		}
		return &Preview{CardsV2: GitHubPullCard(repo, pr, link)}, nil
	case "issues":
		var is ghIssue
		if err := g.get(ctx, base+"/issues/"+l.ref, &is); err != nil {
			return nil, err
		}
		return &Preview{CardsV2: GitHubIssueCard(repo, is, link)}, nil
	default:
		var c ghCommit
		if err := g.get(ctx, base+"/commits/"+l.ref, &c); err != nil {
			return nil, err
		}
		return &Preview{CardsV2: GitHubCommitCard(repo, c, link)}, nil
	}
}

func logins(us []ghUser) string {
	var s []string
	for _, u := range us {
		s = append(s, u.Login)
	}
	return strings.Join(s, ", ")
}

func labelNames(is ghIssue) string {
	var s []string
	for _, l := range is.Labels {
		s = append(s, l.Name)
	}
	return strings.Join(s, ", ")
}

func date(t time.Time) string {
	if t.IsZero() {
		return ""
	}
	return t.In(berlin).Format("02.01.2006 15:04")
}

var berlin = func() *time.Location {
	if l, err := time.LoadLocation("Europe/Berlin"); err == nil {
		return l
	}
	return time.UTC
}()

func GitHubPullCard(repo string, pr ghIssue, link string) []cards.Card {
	state := "Offen"
	switch {
	case pr.Merged:
		state = "Gemergt"
	case pr.State == "closed":
		state = "Geschlossen"
	case pr.Draft:
		state = "Entwurf"
	}
	branches := ""
	if pr.Head != nil && pr.Base != nil {
		branches = pr.Head.Ref + " → " + pr.Base.Ref
	}
	changes := ""
	if pr.ChangedFiles > 0 {
		changes = fmt.Sprintf("%d Dateien, +%d −%d", pr.ChangedFiles, pr.Additions, pr.Deletions)
	}
	return cards.Build(cards.Spec{
		ID:       "github-pull",
		Title:    fmt.Sprintf("#%d %s", pr.Number, pr.Title),
		Subtitle: repo + " · Pull Request",
		Fields: []cards.Field{
			{Label: "Status", Value: state, Icon: "merge"},
			{Label: "Von", Value: pr.User.Login, Icon: "person"},
			{Label: "Branches", Value: branches, Icon: "call_split"},
			{Label: "Änderungen", Value: changes, Icon: "difference"},
			{Label: "Labels", Value: labelNames(pr), Icon: "label"},
			{Label: "Aktualisiert", Value: date(pr.UpdatedAt), Icon: "schedule"},
		},
		Buttons: []cards.Button{{Text: "Auf GitHub öffnen", URL: link}},
	})
}

func GitHubIssueCard(repo string, is ghIssue, link string) []cards.Card {
	state := "Offen"
	if is.State == "closed" {
		state = "Geschlossen"
		if is.StateReason == "not_planned" {
			state = "Geschlossen (nicht geplant)"
		}
	}
	comments := ""
	if is.Comments > 0 {
		comments = fmt.Sprint(is.Comments)
	}
	return cards.Build(cards.Spec{
		ID:       "github-issue",
		Title:    fmt.Sprintf("#%d %s", is.Number, is.Title),
		Subtitle: repo + " · Issue",
		Fields: []cards.Field{
			{Label: "Status", Value: state, Icon: "radio_button_checked"},
			{Label: "Von", Value: is.User.Login, Icon: "person"},
			{Label: "Zugewiesen", Value: logins(is.Assignees), Icon: "assignment_ind"},
			{Label: "Labels", Value: labelNames(is), Icon: "label"},
			{Label: "Kommentare", Value: comments, Icon: "chat"},
			{Label: "Aktualisiert", Value: date(is.UpdatedAt), Icon: "schedule"},
		},
		Buttons: []cards.Button{{Text: "Auf GitHub öffnen", URL: link}},
	})
}

func GitHubCommitCard(repo string, c ghCommit, link string) []cards.Card {
	msg := strings.TrimSpace(c.Commit.Message)
	first, rest, _ := strings.Cut(msg, "\n")
	rest = strings.TrimSpace(rest)
	if r := []rune(rest); len(r) > 300 {
		rest = string(r[:300]) + "…"
	}
	author := c.Commit.Author.Name
	if c.Author != nil && c.Author.Login != "" {
		author = c.Author.Login
	}
	sha := c.SHA
	if len(sha) > 7 {
		sha = sha[:7]
	}
	changes := ""
	if len(c.Files) > 0 {
		changes = fmt.Sprintf("%d Dateien, +%d −%d", len(c.Files), c.Stats.Additions, c.Stats.Deletions)
	}
	return cards.Build(cards.Spec{
		ID:       "github-commit",
		Title:    first,
		Subtitle: repo + " · Commit " + sha,
		Text:     rest,
		Fields: []cards.Field{
			{Label: "Von", Value: author, Icon: "person"},
			{Label: "Datum", Value: date(c.Commit.Author.Date), Icon: "schedule"},
			{Label: "Änderungen", Value: changes, Icon: "difference"},
		},
		Buttons: []cards.Button{{Text: "Auf GitHub öffnen", URL: link}},
	})
}
