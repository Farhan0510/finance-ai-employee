BEGIN;
UPDATE invoices AS i
SET
    ai_decision =
        CASE
            WHEN i.duplicate_check = 'DUPLICATE'
                THEN 'REJECT_DUPLICATE'
            WHEN i.vendor_check IN (
                'NOT_FOUND',
                'BLOCKED',
                'BANK_MISMATCH'
            )
                THEN 'BLOCKED'
            WHEN i.intake_status = 'HUMAN_REVIEW'
                THEN 'HUMAN_REVIEW'
            WHEN i.invoice_type = 'NON_PO'
                THEN 'HUMAN_REVIEW'
            WHEN i.po_match_check IN (
                'PO_NOT_PROVIDED',
                'PO_NOT_FOUND',
                'AMOUNT_MISMATCH'
            )
                THEN 'HUMAN_REVIEW'
            WHEN i.gr_match_check IN (
                'NO_RECEIPT',
                'PARTIAL_RECEIPT'
            )
                THEN 'HUMAN_REVIEW'
            WHEN i.vendor_check = 'PASS'
             AND i.duplicate_check = 'UNIQUE'
             AND i.po_match_check = 'PASS'
             AND i.gr_match_check = 'PASS'
             AND i.risk_level = 'LOW'
                THEN 'READY_FOR_PAYMENT'
            ELSE 'HUMAN_REVIEW'
        END,
    recommended_approver =
        COALESCE(
            (
                SELECT CONCAT(
                    a."ROLE",
                    ' - ',
                    a."APPROVER",
                    ' (',
                    a."EMAIL",
                    ')'
                )
                FROM approval_matrix a
                WHERE
                    CASE
                        WHEN i."WRBTR" IS NULL
                          OR TRIM(i."WRBTR"::text) = ''
                            THEN NULL
                        WHEN i."WRBTR"::text LIKE '%,%'
                         AND i."WRBTR"::text LIKE '%.%'
                         AND POSITION(',' IN REVERSE(i."WRBTR"::text))
                             < POSITION('.' IN REVERSE(i."WRBTR"::text))
                            THEN REPLACE(
                                REPLACE(i."WRBTR"::text, ',', ''),
                                ' ',
                                ''
                            )::numeric
                        WHEN i."WRBTR"::text LIKE '%,%'
                         AND i."WRBTR"::text LIKE '%.%'
                            THEN REPLACE(
                                REPLACE(i."WRBTR"::text, '.', ''),
                                ',',
                                '.'
                            )::numeric
                        WHEN i."WRBTR"::text LIKE '%,%'
                            THEN REPLACE(
                                REPLACE(i."WRBTR"::text, ' ', ''),
                                ',',
                                '.'
                            )::numeric
                        ELSE REPLACE(
                            i."WRBTR"::text,
                            ' ',
                            ''
                        )::numeric
                    END
                    BETWEEN a."MIN_AMT"::numeric
                        AND a."MAX_AMT"::numeric
                ORDER BY a."MIN_AMT"::numeric
                LIMIT 1
            ),
            'APPROVER_NOT_FOUND'
        ),
    ai_summary =
        CASE
            WHEN i.duplicate_check = 'DUPLICATE'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' was rejected because a possible duplicate invoice was detected. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.vendor_check = 'NOT_FOUND'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' was blocked because the vendor was not found in the approved vendor master. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.vendor_check = 'BLOCKED'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' was blocked because the vendor is blocked or marked for deletion. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.vendor_check = 'BANK_MISMATCH'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' was blocked because the invoice bank account differs from the vendor master. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.intake_status = 'HUMAN_REVIEW'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' requires human review because mandatory intake information is incomplete. ',
                    COALESCE(i.intake_reason, ''),
                    ' ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.invoice_type = 'NON_PO'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' is a non-PO invoice and requires manual approval. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.po_match_check = 'AMOUNT_MISMATCH'
             AND i.gr_match_check = 'PARTIAL_RECEIPT'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' requires human review because the invoice amount does not match the purchase order and the goods receipt is partial. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.po_match_check IN (
                'PO_NOT_PROVIDED',
                'PO_NOT_FOUND',
                'AMOUNT_MISMATCH'
            )
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' requires human review because purchase-order validation failed. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.gr_match_check IN (
                'NO_RECEIPT',
                'PARTIAL_RECEIPT'
            )
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' requires human review because goods-receipt validation failed. ',
                    COALESCE(i.exception_reason, '')
                )
            WHEN i.vendor_check = 'PASS'
             AND i.duplicate_check = 'UNIQUE'
             AND i.po_match_check = 'PASS'
             AND i.gr_match_check = 'PASS'
             AND i.risk_level = 'LOW'
                THEN CONCAT(
                    'Invoice ',
                    i."BELNR",
                    ' passed intake, vendor, duplicate, purchase-order and goods-receipt checks and is ready for payment.'
                )
            ELSE CONCAT(
                'Invoice ',
                i."BELNR",
                ' requires human review because one or more validation conditions were not satisfied. ',
                COALESCE(i.exception_reason, '')
            )
        END,
    processed_at = NOW()
WHERE i.intake_status IS NOT NULL
  AND i.vendor_check IS NOT NULL
  AND i.duplicate_check IS NOT NULL
  AND i.po_match_check IS NOT NULL
  AND i.gr_match_check IS NOT NULL
  AND i.ai_decision IS NULL;
COMMIT;