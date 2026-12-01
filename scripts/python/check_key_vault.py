"""
Module 2: read a Key Vault secret the way an application does.

There is no password, key or connection string in this file. DefaultAzureCredential
finds an identity automatically:
  * on your laptop  -> the account you signed in with `az login`
  * inside Azure    -> the resource's managed identity (Functions, Synapse, ...)
So the same code works in both places, and nothing secret is ever committed.

The secret value is NEVER printed: only its length and whether it meets the
password rules. Treat any real secret the same way in your own code.

Usage (from the repository root):
    pip install -r scripts/python/requirements.txt
    az login
    python scripts/python/check_key_vault.py --vault kv-fintrust-dev-kn
"""

import argparse
import sys

from azure.core.exceptions import ClientAuthenticationError, HttpResponseError, ResourceNotFoundError
from azure.identity import DefaultAzureCredential
from azure.keyvault.secrets import SecretClient


def meets_password_rules(value: str) -> bool:
    """Same rules the generator in 01_foundation.sh guarantees."""
    return (
        len(value) >= 16
        and any(c.islower() for c in value)
        and any(c.isupper() for c in value)
        and any(c.isdigit() for c in value)
        and any(not c.isalnum() for c in value)
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Check access to the project Key Vault.")
    parser.add_argument("--vault", required=True, help="Key Vault name, e.g. kv-fintrust-dev-kn")
    parser.add_argument("--secret", default="pg-admin-password", help="secret to test-read")
    args = parser.parse_args()

    vault_url = f"https://{args.vault}.vault.azure.net"
    client = SecretClient(vault_url=vault_url, credential=DefaultAzureCredential())

    try:
        names = sorted(p.name for p in client.list_properties_of_secrets())
        print(f"Vault        : {args.vault}")
        print(f"Secret names : {', '.join(names) if names else '(none)'}")

        secret = client.get_secret(args.secret)
        value = secret.value or ""
        print(f"Read '{args.secret}': {len(value)} characters, value not shown")
        print(f"Password rules met: {'yes' if meets_password_rules(value) else 'NO'}")
        print(f"Version      : {secret.properties.version[:8]}...  "
              f"updated {secret.properties.updated_on:%Y-%m-%d %H:%M} UTC")
        return 0

    except ClientAuthenticationError:
        print("No Azure sign-in found. Run `az login` (or `az login --use-device-code`) and try again.")
    except ResourceNotFoundError:
        print(f"Secret '{args.secret}' does not exist in {args.vault}. Run 01_foundation.sh first.")
    except HttpResponseError as err:
        if err.status_code == 403:
            print("403 Forbidden: you are signed in, but have no data-plane role on this vault.")
            print("You need 'Key Vault Secrets Officer' (or 'Key Vault Secrets User') on the vault.")
            print("New role assignments can take a few minutes to apply.")
        else:
            print(f"Key Vault error {err.status_code}: {err.reason}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
