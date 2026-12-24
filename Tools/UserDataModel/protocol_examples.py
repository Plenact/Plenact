# ==================================================================================================
#  Justin Reina | protocol_examples.py
#  Purpose : Deterministic protocol examples for User Data Model 1.0.
#  License : Proprietary unless otherwise specified in the repository
#  Author  : Justin Reina, Firmware/Embedded & Systems Engineering
#  Created : 2026-10-24
#  Last Rev: 2026-12-24
# ==================================================================================================
"""Deterministic protocol examples for User Data Model 1.0.

Supported User Data Model versions: 1.0. In-memory conformance models only.
Not a database, authentication service, production sync engine or deployable API.
"""

from __future__ import annotations

# ==================================================================================================
# Imports & Globals
# ==================================================================================================
from typing import Any, Callable
from copy import deepcopy
import hashlib
import json

from validate_contract import (
    CONTRACTS,
    ContractError,
    load_json,
    unique_object,
    finite_float,
    reject_constant,
    validate_instance,
)


# ==================================================================================================
# Core Domain
# ==================================================================================================


####################################################################################################
# @class      RevisionExample (class)
# @brief      Exercise revision/retry/deletion rules independently of hosting or app storage.
# @details    Track accepted transactions, revisions and retry receipts in memory.
#
# @section    Purpose
#      Deterministic protocol examples for User Data Model 1.0.
#
# @return     (RevisionExample) Instance of RevisionExample.
####################################################################################################
class RevisionExample:
    ################################################################################################
    # @fcn        __init__
    # @brief      Bind verified test identity/context and an explicit post-transaction graph
    #             validator.
    # @details    Start with independent record and retry state.
    #
    # @param[in]  account_id      Account identifier for the example session.
    # @param[in]  workspace_id    Workspace identifier for the example session.
    # @param[in]  epoch           Server generation used to detect stale requests.
    # @param[in]  validate_state  Callback for checking the proposed state before commit.
    #
    # @return     (None)
    ################################################################################################
    def __init__(
        self, account_id: str, workspace_id: str, epoch: str, validate_state: Callable[..., Any]
    ) -> None:

        self.account_id = account_id
        self.workspace_id = workspace_id
        self.epoch = epoch
        self.validate_state = validate_state
        self.rows = {}
        self.receipts = {}
        self.operation_ids = set()
        self.sequence = 0
        self.change_log = []
        self.expired_before = 0


    ################################################################################################
    # @fcn        apply
    # @brief      Commit a complete transaction or nothing; retain exact-byte successful
    #             receipts.
    # @details    Failure codes include forbidden, payload_too_large, epoch_mismatch.
    #
    # @param[in]  raw_request            Exact bytes used to recognize a retry.
    # @param[in]  authenticated_account  Account identity supplied by the caller.
    #
    # @return     (dict)
    ################################################################################################
    def apply(self, raw_request: bytes, authenticated_account: str) -> dict:

        if authenticated_account != self.account_id:
            raise ContractError("forbidden")
        if len(raw_request) > 8_388_608:
            raise ContractError("payload_too_large")
        value = json.loads(
            raw_request.decode("utf-8"),
            object_pairs_hook=unique_object,
            parse_float=finite_float,
            parse_constant=reject_constant,
        )
        validate_instance(
            value,
            load_json(CONTRACTS / "transaction-request.schema.json"),
            "transaction-request.schema.json",
        )
        if value["workspace_id"] != self.workspace_id:
            raise ContractError("forbidden")
        if value["epoch"] != self.epoch:
            raise ContractError("epoch_mismatch")
        request_hash = hashlib.sha256(raw_request).hexdigest()
        transaction_id = value["transaction_id"]
        if transaction_id in self.receipts:
            receipt = self.receipts[transaction_id]
            if receipt["request_sha256"] != request_hash:
                raise ContractError("idempotency_mismatch")
            return deepcopy(receipt)
        if any(op["operation_id"] in self.operation_ids for op in value["operations"]):
            raise ContractError("idempotency_mismatch")
        proposed = deepcopy(self.rows)
        results = []
        changes = []
        sequence = self.sequence
        for operation in value["operations"]:
            key = (operation["record_type"], operation["record_id"])
            previous = proposed.get(key)
            if any(
                record_id == key[1] and record_type != key[0] for record_type, record_id in proposed
            ):
                raise ContractError("conflict")
            base = operation["base_revision"]
            if base is None:
                if previous is not None:
                    raise ContractError("conflict")
            elif previous is None or previous["deleted"] or previous["revision"] != base:
                raise ContractError("conflict")
            document = operation["document"]
            if (
                document is not None
                and document["payload"].get("account_id", self.account_id) != self.account_id
            ):
                raise ContractError("forbidden")
            sequence += 1
            revision = str(int(previous["revision"]) + 1) if previous is not None else "1"
            row = {
                "user_data_model_version": "1.0",
                "workspace_id": self.workspace_id,
                "record_type": key[0],
                "record_id": key[1],
                "epoch": self.epoch,
                "revision": revision,
                "change_sequence": str(sequence),
                "stored_at_utc": "2026-10-24T12:00:00.000Z",
                "stored_by_account_id": self.account_id,
                "deleted": operation["kind"] == "delete",
                "document": deepcopy(document),
                "asset_content": None,
            }
            if key[0] == "asset" and not row["deleted"]:
                row["asset_content"] = (
                    deepcopy(previous["asset_content"])
                    if previous is not None
                    else {
                        "state": "unavailable",
                        "byte_length": None,
                        "sha256": None,
                        "verified_at_utc": None,
                    }
                )
            proposed[key] = row
            changes.append(row)
            results.append(
                {
                    "operation_id": operation["operation_id"],
                    "record_type": key[0],
                    "record_id": key[1],
                    "revision": revision,
                    "change_sequence": str(sequence),
                    "deleted": row["deleted"],
                }
            )
        # Graph/ownership violations are checked before any durable state changes in this example.
        self.validate_state(proposed)
        receipt = {
            "protocol_version": "1.0",
            "workspace_id": self.workspace_id,
            "epoch": self.epoch,
            "transaction_id": transaction_id,
            "request_sha256": request_hash,
            "receipt_sequence": str(sequence),
            "stored_at_utc": "2026-10-24T12:00:00.000Z",
            "results": results,
        }
        self.rows = proposed
        self.sequence = sequence
        self.change_log.extend(deepcopy(changes))
        self.operation_ids.update(op["operation_id"] for op in value["operations"])
        self.receipts[transaction_id] = deepcopy(receipt)
        return receipt


    ################################################################################################
    # @fcn        snapshot
    # @brief      Freeze current rows and all deletion markers without changing pending client
    #             work.
    # @details    Capture the current sequence fence alongside the record state.
    #
    # @return     (dict)
    ################################################################################################
    def snapshot(self) -> dict:

        return {
            "epoch": self.epoch,
            "fence": self.sequence,
            "records": [deepcopy(self.rows[key]) for key in sorted(self.rows)],
        }


    ################################################################################################
    # @fcn        expire_delta_history
    # @brief      Compact only the change log; receipts and tombstones remain available
    #             indefinitely.
    # @details    Leave transaction receipts available to recognize retries.
    #
    # @return     (None)
    ################################################################################################
    def expire_delta_history(self) -> None:

        self.expired_before = self.sequence
        self.change_log = []


    ################################################################################################
    # @fcn        changes
    # @brief      Demonstrate cursor expiry without imposing an expiry on local user data.
    # @details    Failure codes include cursor_expired.
    #
    # @param[in]  after  Last change sequence already read.
    #
    # @return     (list[dict])
    ################################################################################################
    def changes(self, after: int) -> list[dict]:

        if after < self.expired_before:
            raise ContractError("cursor_expired")
        return [deepcopy(r) for r in self.change_log if int(r["change_sequence"]) > after]


####################################################################################################
# @class      ChunkExample (class)
# @brief      Exercise resumable exact-byte chunk integrity, not storage or file-format
#             validation.
# @details    Verify individual chunks before checking the assembled file.
#
# @section    Purpose
#      Deterministic protocol examples for User Data Model 1.0.
#
# @return     (ChunkExample) Instance of ChunkExample.
####################################################################################################
class ChunkExample:
    ################################################################################################
    # @fcn        __init__
    # @brief      Retain immutable upload expectations and initially unverified chunks.
    # @details    Prepare an empty upload for the declared file size and digest.
    #
    # @param[in]  size         Expected file size in bytes.
    # @param[in]  sha256       Expected digest of the complete upload.
    # @param[in]  chunk_bytes  Maximum bytes per upload chunk.
    #
    # @return     (None)
    ################################################################################################
    def __init__(self, size: int, sha256: str, chunk_bytes: int = 262144) -> None:

        self.size = size
        self.sha256 = sha256
        self.chunk_bytes = chunk_bytes
        self.parts = {}
        self.verified = False


    ################################################################################################
    # @fcn        put
    # @brief      Accept an identical retry; reject wrong length/hash or replacement at the same
    #             index.
    # @details    Failure codes include invalid_chunk_index, integrity_mismatch, conflict.
    #
    # @param[in]  index         Position of this chunk in the upload.
    # @param[in]  data          Binary input for this operation.
    # @param[in]  chunk_sha256  Expected digest for this chunk.
    #
    # @return     (None)
    ################################################################################################
    def put(self, index: int, data: bytes, chunk_sha256: str) -> None:

        count = (self.size + self.chunk_bytes - 1) // self.chunk_bytes
        if not 0 <= index < count:
            raise ContractError("invalid_chunk_index")
        expected = min(self.chunk_bytes, self.size - index * self.chunk_bytes)
        if len(data) != expected or hashlib.sha256(data).hexdigest() != chunk_sha256:
            raise ContractError("integrity_mismatch")
        if index in self.parts and self.parts[index] != data:
            raise ContractError("conflict")
        self.parts[index] = bytes(data)


    ################################################################################################
    # @fcn        commit
    # @brief      Verify the concatenated original bytes before reporting any successful
    #             completion.
    # @details    Failure codes include incomplete_upload, integrity_mismatch.
    #
    # @return     (bytes)
    ################################################################################################
    def commit(self) -> bytes:

        count = (self.size + self.chunk_bytes - 1) // self.chunk_bytes
        if set(self.parts) != set(range(count)):
            raise ContractError("incomplete_upload")
        data = b"".join(self.parts[index] for index in range(count))
        if len(data) != self.size or hashlib.sha256(data).hexdigest() != self.sha256:
            raise ContractError("integrity_mismatch")
        self.verified = True
        return data
