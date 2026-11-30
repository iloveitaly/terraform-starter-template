"Encode a standard-library scrypt hash in Hermes' password format"

import base64
import hashlib
import json
import secrets
import sys

SCRYPT_N = 2**14
SCRYPT_R = 8
SCRYPT_P = 1
HASH_BYTES = 32
SALT_BYTES = 16


def main() -> None:
    request = json.load(sys.stdin)
    if request:
        password = request["password"]
        assert isinstance(password, str) and password, (
            "missing Hermes dashboard password"
        )
        salt = base64.b64decode(request["salt"], validate=True)
    else:
        # a bootstrap dashboard can start securely before SSH provisioning supplies the vault credential
        password = secrets.token_hex(HASH_BYTES)
        salt = secrets.token_bytes(SALT_BYTES)

    digest = hashlib.scrypt(
        password.encode(),
        salt=salt,
        n=SCRYPT_N,
        r=SCRYPT_R,
        p=SCRYPT_P,
        dklen=HASH_BYTES,
    )
    salt_b64 = base64.b64encode(salt).decode()
    digest_b64 = base64.b64encode(digest).decode()
    print(f"scrypt${SCRYPT_N}${SCRYPT_R}${SCRYPT_P}${salt_b64}${digest_b64}")


if __name__ == "__main__":
    main()
