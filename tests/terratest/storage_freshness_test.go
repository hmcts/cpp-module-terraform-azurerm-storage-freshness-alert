package test

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gruntwork-io/terratest/modules/random"
	"github.com/gruntwork-io/terratest/modules/retry"
	"github.com/gruntwork-io/terratest/modules/shell"
	"github.com/gruntwork-io/terratest/modules/terraform"
	test_structure "github.com/gruntwork-io/terratest/modules/test-structure"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// Runs the mocked unit tests in tests/*.tftest.hcl.
func TestTerraformUnit(t *testing.T) {
	root, err := filepath.Abs("../..")
	require.NoError(t, err)

	shell.RunCommand(t, shell.Command{Command: "terraform", Args: []string{"init", "-backend=false", "-input=false"}, WorkingDir: root})
	shell.RunCommand(t, shell.Command{Command: "terraform", Args: []string{"test"}, WorkingDir: root})
}

// Deploys the example, writes a blob under one source, waits for it to reach Log Analytics, then runs
// the module's query: only the source that was never written should come back.
func TestTerraformStorageFreshnessAlert(t *testing.T) {
	copyRoot := test_structure.CopyTerraformFolderToTemp(t, "../..", ".")
	terraformDir := filepath.Join(copyRoot, "example")

	terraformOptions := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
		TerraformDir: terraformDir,
		Upgrade:      true,
		VarFiles:     []string{"for_terratest.tfvars"},
		// Unique per run so parallel runs don't clash.
		Vars: map[string]interface{}{"resource_group_name": "rg-lab-cpp-freshness-" + strings.ToLower(random.UniqueId())},
	})

	defer terraform.Destroy(t, terraformOptions)
	terraform.InitAndApplyAndIdempotent(t, terraformOptions)

	assert.NotEmpty(t, terraform.Output(t, terraformOptions, "alert_id"))
	assert.NotEmpty(t, terraform.Output(t, terraformOptions, "diagnostic_setting_id"))

	account := terraform.Output(t, terraformOptions, "storage_account_name")
	key := terraform.Output(t, terraformOptions, "storage_account_key")
	workspace := terraform.Output(t, terraformOptions, "workspace_customer_id")
	query := terraform.Output(t, terraformOptions, "query")

	blob := filepath.Join(t.TempDir(), "backup.txt")
	require.NoError(t, os.WriteFile(blob, []byte("backup"), 0o600))

	// Diagnostic settings can take a few minutes to start sending logs, so keep writing until one arrives.
	// Bounded at 15 minutes so a slow run still destroys before the go test timeout.
	retry.DoWithRetry(t, "wait for the write to reach Log Analytics", 30, 30*time.Second, func() (string, error) {
		if _, err := shell.RunCommandAndGetOutputE(t, shell.Command{
			Command: "az",
			Args: []string{"storage", "blob", "upload", "--overwrite", "--only-show-errors",
				"--account-name", account, "--account-key", key,
				"--container-name", "backups", "--name", "fresh/backup.txt", "--file", blob},
		}); err != nil {
			return "", err
		}
		rows, err := runQueryE(t, workspace, "StorageBlobLogs | where AccountName == '"+account+"' and ObjectKey has '/fresh/' | count")
		if err != nil {
			return "", err
		}
		if len(rows) == 1 && rows[0]["Count"] != "0" {
			return "", nil
		}
		return "", fmt.Errorf("write not logged yet")
	})

	stale := map[string]bool{}
	for _, row := range runQuery(t, workspace, query) {
		stale[row["Source"]] = true
	}
	assert.Equal(t, map[string]bool{"stale": true}, stale)
}

func runQuery(t *testing.T, workspace string, query string) []map[string]string {
	rows, err := runQueryE(t, workspace, query)
	require.NoError(t, err)
	return rows
}

func runQueryE(t *testing.T, workspace string, query string) ([]map[string]string, error) {
	args := []string{"monitor", "log-analytics", "query", "-w", workspace, "--analytics-query", query, "-o", "json"}
	// Use the test subscription's tenant when the CLI is logged in to several.
	if subscription := os.Getenv("ARM_SUBSCRIPTION_ID"); subscription != "" {
		args = append(args, "--subscription", subscription)
	}
	out, err := shell.RunCommandAndGetOutputE(t, shell.Command{Command: "az", Args: args})
	if err != nil {
		// The table doesn't exist until the first log arrives.
		if strings.Contains(out, "Failed to resolve table") {
			return nil, nil
		}
		return nil, err
	}

	start := strings.Index(out, "[")
	if start < 0 {
		return nil, fmt.Errorf("unexpected query output: %s", out)
	}

	var raw []map[string]interface{}
	if err := json.Unmarshal([]byte(out[start:]), &raw); err != nil {
		return nil, err
	}

	rows := make([]map[string]string, 0, len(raw))
	for _, r := range raw {
		row := map[string]string{}
		for k, v := range r {
			if v != nil {
				row[k] = strings.TrimSpace(strings.Trim(jsonString(v), "\""))
			}
		}
		rows = append(rows, row)
	}
	return rows, nil
}

func jsonString(v interface{}) string {
	b, _ := json.Marshal(v)
	return string(b)
}
