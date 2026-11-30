# cpp-module-terraform-azurerm-storage-freshness-alert

Alerts when data that should arrive in a storage account on a schedule stops arriving: no successful write under a
path within a set number of hours. Use it for backups, snapshots, exports or ingest drops.

It creates:

- a diagnostic setting that sends the account's blob `StorageWrite` logs to Log Analytics (optional);
- one log search alert for the account. It fires separately for each source that is overdue and resolves itself
  after a write arrives (within about 2 hours, once two runs in a row find nothing overdue).

## Usage

```hcl
module "storage_freshness" {
  source = "git::https://github.com/hmcts/cpp-module-terraform-azurerm-storage-freshness-alert.git?ref=main"

  name                       = "sampdngfconfigbkp01-freshness"
  resource_group_name        = "RG-MPD-INT-01"
  storage_account_id         = module.storage_account["sampdngfconfigbkp01"].storage_account_id
  log_analytics_workspace_id = data.azurerm_log_analytics_workspace.main.id
  action_group_ids           = [data.azurerm_monitor_action_group.platform.id]
  alert_enabled              = false # see "Rolling out"

  sources = {
    ngf-imz = { path_prefix = "ngf-imz/MPDIMZBNGF/snapshots/" }
    ngf-dmz = { path_prefix = "ngf-dmz/MPDDMZBNGF/snapshots/", max_age_hours = 26 }
  }
}
```

- `path_prefix` starts with the container name. Only successful writes (`PutBlob`, `PutBlockList`) under it count.
  Point it at something that is written only when the job succeeds; for restic, that is the `snapshots/` folder,
  because failed runs still write lock files.
- `max_age_hours` defaults to 48, the most a log search alert can look back.
- Prefixes must not overlap.

## How it works

The alert runs every hour over the last 2 days of `StorageBlobLogs`. It finds the latest successful write under each
source and returns the sources that have none newer than their `max_age_hours`. It starts from the list of expected
sources, so a source that was never written also fires, and so does every source if the workspace has no
`StorageBlobLogs` table yet. The query is available as the `query` output; to run it in the workspace by hand, set the
time range to the last 2 days.

Consumers use `ref=main`, so keep changes backwards-compatible: add inputs with defaults, don't rename or remove them.

## Rolling out

Logs only start once the diagnostic setting exists, so a new alert would fire for every source until each one is
written. Apply with `alert_enabled = false`, check the writes appear in `StorageBlobLogs`, then set it to `true`.
After the first apply, plan again and check there are no changes; the tests only check this on azurerm 4.x.

To test the alert, add a source that nothing writes to, for example `test = { path_prefix = "<container>/alert-test/", max_age_hours = 1 }`.
It should fire within about an hour; remove it and the alert resolves.

## Limits

- **Up to 48 hours.** Log search alerts look back at most 2 days, so this can't watch sources that are written less
  often (for example weekly). Alert on the producing job's own failures instead.
- **Cost.** Every write to the account is logged. That's cheap for backup accounts (hundreds of writes a day) but can
  be expensive on busy accounts. Estimate the write volume first.
- **Workspace caps.** If the workspace has a daily cap and hits it, logs stop and the alert fires falsely. Use a
  workspace without a cap or with plenty of headroom.
- **Data Lake (HNS) accounts.** Writes through the DFS endpoint may log different operation names. Check
  `StorageBlobLogs` and set `operations` to match.
- **Existing diagnostic settings.** A resource can have at most 5, and one category can't go to the same workspace
  twice. If the account already sends `StorageWrite` to the workspace, set `create_diagnostic_setting = false`.
- **Blob only.** Azure Files and Table storage aren't supported.
- **No managed identity.** The alert runs its query as whoever last created or updated it (usually the pipeline's
  identity), so that identity must keep read access to the workspace.

## Testing

- `terraform test` runs mocked unit tests (`tests/*.tftest.hcl`): query rendering and input validation.
- The pipeline runs `tests/terratest` in the lab subscription. It deploys `example/` (account, workspace, action group
  and this module), writes a blob under one source, waits for it to reach Log Analytics, and checks that the query
  returns only the source that was never written. It takes about 10 minutes, most of it waiting for the logs.
  It checks the query, not that the alert fires; that needs hours of waiting, so test it on rollout instead
  (see "Rolling out").

To run the tests locally (needs Go and the Azure CLI, logged in to a subscription you can deploy to):

```shell
cd tests/terratest
export ARM_SUBSCRIPTION_ID=<subscription id>
# Only if the subscription's policy needs extra tags, for example a CFT sandbox:
export TF_VAR_extra_tags='{"environment":"sandbox","application":"core","businessArea":"crime","builtFrom":"https://github.com/hmcts/cpp-module-terraform-azurerm-storage-freshness-alert","expiresAfter":"<yyyy-mm-dd>"}'
go test -v -timeout 60m .
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.3.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 3.103.1, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | 5.15.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_monitor_diagnostic_setting.blob](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_monitor_scheduled_query_rules_alert_v2.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_scheduled_query_rules_alert_v2) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_action_group_ids"></a> [action\_group\_ids](#input\_action\_group\_ids) | Action groups to notify. | `list(string)` | n/a | yes |
| <a name="input_alert_enabled"></a> [alert\_enabled](#input\_alert\_enabled) | Whether the alert rule is enabled. Logs only start when the diagnostic setting is created, so deploy with false and enable once the first write is logged. | `bool` | `true` | no |
| <a name="input_create_diagnostic_setting"></a> [create\_diagnostic\_setting](#input\_create\_diagnostic\_setting) | Send the account's blob StorageWrite logs to the workspace. Set to false if another diagnostic setting already does. | `bool` | `true` | no |
| <a name="input_description"></a> [description](#input\_description) | Alert description. Defaults to one built from the account and sources. | `string` | `null` | no |
| <a name="input_diagnostic_setting_name"></a> [diagnostic\_setting\_name](#input\_diagnostic\_setting\_name) | Name of the diagnostic setting on the blob service. | `string` | `"storage-freshness"` | no |
| <a name="input_evaluation_frequency"></a> [evaluation\_frequency](#input\_evaluation\_frequency) | How often the alert runs. | `string` | `"PT1H"` | no |
| <a name="input_location"></a> [location](#input\_location) | Location of the alert rule. | `string` | `"uksouth"` | no |
| <a name="input_log_analytics_workspace_id"></a> [log\_analytics\_workspace\_id](#input\_log\_analytics\_workspace\_id) | Log Analytics workspace that receives the blob logs and that the alert queries. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name of the alert rule. | `string` | n/a | yes |
| <a name="input_operations"></a> [operations](#input\_operations) | Blob log operations that count as a write. Accounts written through the Data Lake (DFS) endpoint may log other operation names. | `list(string)` | <pre>[<br/>  "PutBlob",<br/>  "PutBlockList"<br/>]</pre> | no |
| <a name="input_resource_group_name"></a> [resource\_group\_name](#input\_resource\_group\_name) | Resource group for the alert rule. | `string` | n/a | yes |
| <a name="input_severity"></a> [severity](#input\_severity) | Alert severity, 0 (critical) to 4 (verbose). | `number` | `2` | no |
| <a name="input_sources"></a> [sources](#input\_sources) | Paths where data is expected, keyed by a short name that appears in the alert.<br/>path\_prefix starts with the container name, e.g. "backups/server01/". Only writes under it count.<br/>max\_age\_hours is how long the path can go without a successful write before the alert fires (1 to 48). | <pre>map(object({<br/>    path_prefix   = string<br/>    max_age_hours = optional(number, 48)<br/>  }))</pre> | n/a | yes |
| <a name="input_storage_account_id"></a> [storage\_account\_id](#input\_storage\_account\_id) | ID of the storage account to watch. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for the alert rule. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_alert_id"></a> [alert\_id](#output\_alert\_id) | ID of the alert rule. |
| <a name="output_diagnostic_setting_id"></a> [diagnostic\_setting\_id](#output\_diagnostic\_setting\_id) | ID of the diagnostic setting, or null when create\_diagnostic\_setting is false. |
| <a name="output_query"></a> [query](#output\_query) | The rendered KQL query, for running by hand in the workspace. |
<!-- END_TF_DOCS -->

## Contributing

We use pre-commit hooks for validating the terraform format and maintaining the documentation automatically.
Install it with:

```shell
$ brew install pre-commit terraform-docs
$ pre-commit install
```

If you add a new hook make sure to run it against all files:
```shell
$ pre-commit run --all-files
```
