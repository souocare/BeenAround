"""Focused tests for parsing untrusted personal import documents."""

import pytest

from app.schemas.personal_import import (
    MAX_IMPORT_BYTES,
    PersonalImportDocumentError,
    parse_personal_import,
)


@pytest.mark.parametrize(
    ("content", "expected_error"),
    [
        (
            b"",
            "The import document is empty.",
        ),
        (
            b"\xff",
            "The import document is not valid UTF-8 JSON.",
        ),
        (
            b"{",
            "The import document is not valid UTF-8 JSON.",
        ),
        (
            b"[]",
            "The import document must contain a JSON object.",
        ),
        (
            b'{"format":"other"}',
            "Unsupported personal import format.",
        ),
        (
            b'{"format":"beenaround.personal-export","schema_version":2}',
            "Unsupported personal import schema version.",
        ),
        (
            b'{"format":"beenaround.personal-export","schema_version":true}',
            "Unsupported personal import schema version.",
        ),
        (
            b'{"format":"first","format":"second"}',
            "The import document contains duplicate JSON properties.",
        ),
        (
            b'{"value":NaN}',
            "The import document contains invalid numeric values.",
        ),
        (
            b'{"format":"beenaround.personal-export","schema_version":1}',
            "The import document does not match the supported schema.",
        ),
    ],
)
def test_parser_rejects_invalid_documents(
    content: bytes,
    expected_error: str,
) -> None:
    with pytest.raises(
        PersonalImportDocumentError,
        match=expected_error,
    ):
        parse_personal_import(content)


def test_parser_rejects_oversized_document() -> None:
    content = b" " * (MAX_IMPORT_BYTES + 1)

    with pytest.raises(
        PersonalImportDocumentError,
        match="The import document exceeds the maximum supported size.",
    ):
        parse_personal_import(content)
