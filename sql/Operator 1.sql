BEGIN;
UPDATE invoices
SET
    invoice_type =
        CASE
            WHEN "EBELN" IS NOT NULL THEN 'PO'
            ELSE 'NON_PO'
        END,
    intake_status =
        CASE
            WHEN NULLIF(TRIM(COALESCE("XBLNR", '')), '') IS NULL
              OR "LIFNR" IS NULL
              OR NULLIF(TRIM(COALESCE("WAERS", '')), '') IS NULL
              OR "WRBTR" IS NULL
            THEN 'HUMAN_REVIEW'
            ELSE 'SUCCESS'
        END,
    intake_reason =
        CASE
            WHEN NULLIF(TRIM(COALESCE("XBLNR", '')), '') IS NULL
                THEN 'Missing supplier invoice number.'
            WHEN "LIFNR" IS NULL
                THEN 'Missing vendor number.'
            WHEN NULLIF(TRIM(COALESCE("WAERS", '')), '') IS NULL
                THEN 'Missing currency.'
            WHEN "WRBTR" IS NULL
                THEN 'Missing invoice amount.'
            WHEN "EBELN" IS NOT NULL
                THEN 'Mandatory fields complete. Classified as PO invoice.'
            ELSE
                'Mandatory fields complete. Classified as NON_PO invoice.'
        END,
    intake_processed_at = NOW()
WHERE intake_status IS NULL;
COMMIT;
SELECT
    COUNT(*) FILTER (
        WHERE intake_status = 'SUCCESS'
    ) AS total_success,
    COUNT(*) FILTER (
        WHERE intake_status = 'HUMAN_REVIEW'
    ) AS total_human_review,
    COUNT(*) FILTER (
        WHERE intake_processed_at IS NOT NULL
    ) AS total_processed,
    COUNT(*) FILTER (
        WHERE intake_status IS NULL
    ) AS remaining_unprocessed
FROM invoices;