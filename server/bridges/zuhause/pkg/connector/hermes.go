package connector

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// HermesClient spricht die OpenAI-kompatible Responses-API von Hermes (hermes-agent, api_server).
//
// Anfrage: POST <url>/v1/responses mit "Authorization: Bearer <API_SERVER_KEY>" und
// {"input": "<Text>", "conversation": "<Name>", "store": true}. Hermes merkt sich je Name die letzte
// Antwort und hängt die nächste Frage daran an (wie previous_response_id), so bleibt pro Matrix-Nutzer
// ein Gespräch bestehen, auch über Neustarts der Bridge hinweg. Die Antwort steht in output[] als
// {"type": "message", "content": [{"type": "output_text", "text": "…"}]}.
type HermesClient struct {
	BaseURL string
	Key     string
	Model   string
	HTTP    *http.Client
}

// Configured sagt, ob eine Hermes-Adresse eingetragen ist.
func (c *HermesClient) Configured() bool {
	return c != nil && c.BaseURL != ""
}

type hermesResponse struct {
	Status string `json:"status"`
	Output []struct {
		Type    string `json:"type"`
		Role    string `json:"role"`
		Content []struct {
			Type string `json:"type"`
			Text string `json:"text"`
		} `json:"content"`
	} `json:"output"`
	Error *struct {
		Message string `json:"message"`
	} `json:"error"`
}

// Ask schickt eine Nachricht in das benannte Gespräch und liefert Hermes' Antworttext.
func (c *HermesClient) Ask(ctx context.Context, conversation, text string) (string, error) {
	body := map[string]any{"input": text, "conversation": conversation, "store": true}
	if c.Model != "" {
		body["model"] = c.Model
	}
	data, err := json.Marshal(body)
	if err != nil {
		return "", err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, strings.TrimRight(c.BaseURL, "/")+"/v1/responses", bytes.NewReader(data))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")
	if c.Key != "" {
		req.Header.Set("Authorization", "Bearer "+c.Key)
	}
	httpClient := c.HTTP
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 3 * time.Minute}
	}
	resp, err := httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("Hermes nicht erreichbar: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		snippet, _ := io.ReadAll(io.LimitReader(resp.Body, 300))
		return "", fmt.Errorf("Hermes antwortet mit HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(snippet)))
	}
	var parsed hermesResponse
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil {
		return "", fmt.Errorf("Antwort von Hermes nicht lesbar: %w", err)
	}
	var parts []string
	for _, item := range parsed.Output {
		if item.Type != "message" {
			continue
		}
		for _, c := range item.Content {
			if c.Type == "output_text" && strings.TrimSpace(c.Text) != "" {
				parts = append(parts, strings.TrimSpace(c.Text))
			}
		}
	}
	if len(parts) == 0 {
		if parsed.Error != nil && parsed.Error.Message != "" {
			return "", fmt.Errorf("Hermes: %s", parsed.Error.Message)
		}
		return "", fmt.Errorf("Hermes hat keine Antwort geliefert (Status %q)", parsed.Status)
	}
	return strings.Join(parts, "\n\n"), nil
}
