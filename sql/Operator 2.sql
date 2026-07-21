BEGIN;

DROP TABLE IF EXISTS op2_target;

CREATE TEMP TABLE op2_target AS
SELECT
    i."BELNR",
    i."XBLNR",
    i."LIFNR",
    i."WRBTR",
    i."WAERS",
    i."BANK_ON_INV"
FROM invoices i
WHERE i.intake_status = 'SUCCESS'
  AND i.vendor_check IS NULL
  AND i.duplicate_check IS NULL
ORDER BY i."BELNR"
LIMIT 1;

WITH assessment AS (
    SELECT
        t."BELNR",

        CASE
            WHEN v."LIFNR" IS NULL
                THEN 'NOT_FOUND'
            WHEN UPPER(TRIM(COALESCE(v."SPERR", ''))) = 'X'
              OR UPPER(TRIM(COALESCE(v."LOEVM", ''))) = 'X'
                THEN 'BLOCKED'
            WHEN NULLIF(TRIM(COALESCE(t."BANK_ON_INV", '')), '') IS NOT NULL
             AND REGEXP_REPLACE(
                    UPPER(COALESCE(t."BANK_ON_INV", '')),
                    '[^A-Z0-9]',
                    '',
                    'g'
                 )
                 <>
                 REGEXP_REPLACE(
                    UPPER(COALESCE(v."BANKN", '')),
                    '[^A-Z0-9]',
                    '',
                    'g'
                 )
                THEN 'BANK_MISMATCH'
            ELSE 'PASS'
        END AS vendor_result,

        CASE
            WHEN EXISTS (
                SELECT 1
                FROM invoices x
                WHERE x."BELNR" <> t."BELNR"
                  AND x."LIFNR" = t."LIFNR"
                  AND UPPER(TRIM(COALESCE(x."XBLNR", '')))
                      =
                      UPPER(TRIM(COALESCE(t."XBLNR", '')))
                  AND x."WRBTR" = t."WRBTR"
            )
                THEN 'DUPLICATE'
            ELSE 'UNIQUE'
        END AS duplicate_result

    FROM op2_target t
    LEFT JOIN vendors v
        ON v."LIFNR" = t."LIFNR"
)

UPDATE invoices i
SET
    vendor_check = a.vendor_result,

    duplicate_check = a.duplicate_result,

    risk_level =
        CASE
            WHEN a.duplicate_result = 'DUPLICATE'
                THEN 'CRITICAL'
            WHEN a.vendor_result = 'BANK_MISMATCH'
                THEN 'CRITICAL'
            WHEN a.vendor_result IN ('NOT_FOUND', 'BLOCKED')
                THEN 'HIGH'
            ELSE 'LOW'
        END,

    exception_reason =
        CASE
            WHEN a.duplicate_result = 'DUPLICATE'
             AND a.vendor_result = 'BANK_MISMATCH'
                THEN 'Possible duplicate invoice and invoice bank account differs from vendor master.'
            WHEN a.duplicate_result = 'DUPLICATE'
                THEN 'Possible duplicate: same vendor, supplier invoice number and amount already exist.'
            WHEN a.vendor_result = 'NOT_FOUND'
                THEN 'Vendor was not found in the approved vendor master.'
            WHEN a.vendor_result = 'BLOCKED'
                THEN 'Vendor is blocked or marked for deletion.'
            WHEN a.vendor_result = 'BANK_MISMATCH'
                THEN 'Invoice bank account differs from the vendor master.'
            ELSE NULL
        END

FROM assessment a
WHERE i."BELNR" = a."BELNR";

COMMIT;

SELECT
    CASE
        WHEN EXISTS (SELECT 1 FROM op2_target)
        THEN 'PROCESSED'
        ELSE 'NO_ELIGIBLE_INVOICE'
    END AS run_status,

    i."BELNR",
    i."XBLNR",
    i."LIFNR",
    i."WRBTR",
    i.vendor_check,
    i.duplicate_check,
    i.risk_level,
    i.exception_reason

FROM (SELECT 1) s
LEFT JOIN op2_target t ON TRUE
LEFT JOIN invoices i
    ON i."BELNR" = t."BELNR";