UPDATE invoices AS i
SET
    po_match_check =
        CASE
            WHEN i.invoice_type = 'NON_PO'
                THEN 'NOT_APPLICABLE'
            WHEN i."EBELN" IS NULL
                THEN 'PO_NOT_PROVIDED'
            WHEN NOT EXISTS (
                SELECT 1
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            )
                THEN 'PO_NOT_FOUND'
            WHEN ABS(
                i."WRBTR"::numeric -
                COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)
            )
            <= GREATEST(
                50,
                ABS(COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)) * 0.02
            )
                THEN 'PASS'
            ELSE 'AMOUNT_MISMATCH'
        END,
    gr_match_check =
        CASE
            WHEN i.invoice_type = 'NON_PO'
                THEN 'NOT_APPLICABLE'
            WHEN i."EBELN" IS NULL
                THEN 'NOT_APPLICABLE'
            WHEN NOT EXISTS (
                SELECT 1
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            )
                THEN 'NOT_APPLICABLE'
            WHEN NOT EXISTS (
                SELECT 1
                FROM goods_receipts g
                WHERE g."EBELN" = i."EBELN"
            )
                THEN 'NO_RECEIPT'
            WHEN COALESCE((
                SELECT SUM(
                    CASE
                        WHEN UPPER(TRIM(COALESCE(g."SHKZG", 'S'))) = 'H'
                            THEN -g."MENGE"
                        ELSE g."MENGE"
                    END
                )
                FROM goods_receipts g
                WHERE g."EBELN" = i."EBELN"
            ), 0)
            <
            COALESCE((
                SELECT SUM(p."MENGE")
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            ), 0)
                THEN 'PARTIAL_RECEIPT'
            ELSE 'PASS'
        END,
    risk_level =
        CASE
            WHEN i.risk_level = 'CRITICAL'
                THEN 'CRITICAL'
            WHEN i.risk_level = 'HIGH'
                THEN 'HIGH'
            WHEN i.invoice_type = 'NON_PO'
                THEN 'MEDIUM'
            WHEN i."EBELN" IS NULL
                THEN 'HIGH'
            WHEN NOT EXISTS (
                SELECT 1
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            )
                THEN 'HIGH'
            WHEN ABS(
                i."WRBTR"::numeric -
                COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)
            )
            >
            GREATEST(
                50,
                ABS(COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)) * 0.02
            )
                THEN 'HIGH'
            WHEN NOT EXISTS (
                SELECT 1
                FROM goods_receipts g
                WHERE g."EBELN" = i."EBELN"
            )
                THEN 'MEDIUM'
            ELSE COALESCE(i.risk_level, 'LOW')
        END,
    exception_reason =
        CASE
            WHEN i.invoice_type = 'NON_PO'
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'Non-PO invoice requires a separate approval workflow.'
                )
            WHEN i."EBELN" IS NULL
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'Purchase order number is missing.'
                )
            WHEN NOT EXISTS (
                SELECT 1
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            )
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'Purchase order was not found in PO items.'
                )
            WHEN ABS(
                i."WRBTR"::numeric -
                COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)
            )
            >
            GREATEST(
                50,
                ABS(COALESCE((
                    SELECT SUM(p."NETWR"::numeric)
                    FROM po_items p
                    WHERE p."EBELN" = i."EBELN"
                ), 0)) * 0.02
            )
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'Invoice amount does not match the purchase order value.'
                )
            WHEN NOT EXISTS (
                SELECT 1
                FROM goods_receipts g
                WHERE g."EBELN" = i."EBELN"
            )
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'No goods receipt was found for the purchase order.'
                )
            WHEN COALESCE((
                SELECT SUM(
                    CASE
                        WHEN UPPER(TRIM(COALESCE(g."SHKZG", 'S'))) = 'H'
                            THEN -g."MENGE"
                        ELSE g."MENGE"
                    END
                )
                FROM goods_receipts g
                WHERE g."EBELN" = i."EBELN"
            ), 0)
            <
            COALESCE((
                SELECT SUM(p."MENGE")
                FROM po_items p
                WHERE p."EBELN" = i."EBELN"
            ), 0)
                THEN CONCAT_WS(
                    '; ',
                    NULLIF(i.exception_reason, ''),
                    'Goods receipt quantity is lower than the ordered quantity.'
                )
            ELSE i.exception_reason
        END
WHERE i.intake_status = 'SUCCESS'
  AND i.vendor_check IS NOT NULL
  AND i.duplicate_check IS NOT NULL
  AND i.po_match_check IS NULL
  AND i.gr_match_check IS NULL;
SELECT
    COUNT(*) FILTER (WHERE po_match_check = 'PASS') AS po_pass,
    COUNT(*) FILTER (WHERE po_match_check = 'AMOUNT_MISMATCH') AS amount_mismatch,
    COUNT(*) FILTER (WHERE po_match_check = 'PO_NOT_FOUND') AS po_not_found,
    COUNT(*) FILTER (WHERE po_match_check = 'NOT_APPLICABLE') AS non_po,
    COUNT(*) FILTER (WHERE gr_match_check = 'PASS') AS gr_pass,
    COUNT(*) FILTER (WHERE gr_match_check = 'PARTIAL_RECEIPT') AS partial_receipt,
    COUNT(*) FILTER (WHERE gr_match_check = 'NO_RECEIPT') AS no_receipt
FROM invoices
WHERE po_match_check IS NOT NULL
   OR gr_match_check IS NOT NULL;