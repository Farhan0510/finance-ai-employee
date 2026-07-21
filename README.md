# Finance AP AI Employee

AI-powered Accounts Payable Automation using Supervity, PostgreSQL and Generative AI.

---

## Overview

Finance AP AI Employee is a multi-agent workflow that automates invoice validation for enterprise Accounts Payable teams.

The solution validates invoices against vendor master data, purchase orders and goods receipts before assigning the correct approver and generating an AI-powered executive review.

---

## Features

- Multi-Agent Architecture
- Orchestrator Workflow
- PostgreSQL Integration
- Vendor Validation
- Duplicate Invoice Detection
- Purchase Order Matching
- Goods Receipt Matching
- Rule-Based Approval Routing
- AI Executive Summary Generation
- Persistent Audit Trail

---

## Architecture

![Architecture](docs/architecture.png)
                    Invoice
                        │
                        ▼
              Finance AP AI Employee
                 (Orchestrator)
                        │
     ┌──────────────────┼──────────────────┐
     ▼                  ▼                  ▼
Operator 1         Operator 2         Operator 3
Invoice Intake     Vendor Check       PO & GR Match
     │                  │                  │
     └──────────────┬───┴──────────────────┘
                    ▼
              Operator 4
        Decision & Approval Routing
                    │
                    ▼
              Operator 5
          AI Finance Reviewer
                    │
                    ▼
         PostgreSQL Audit Trail
                    │
                    ▼
           Human Finance Team

---

## Workflow

Invoice

↓

Operator 1 – Invoice Intake

↓

Operator 2 – Vendor Validation & Duplicate Detection

↓

Operator 3 – Purchase Order & Goods Receipt Matching

↓

Operator 4 – Decision & Approval Routing

↓

Operator 5 – AI Finance Reviewer

↓

Finance Reviewer

---

## Technology Stack

- Supervity Auto
- PostgreSQL
- Supabase
- SQL
- Python
- Generative AI

---

## AI Output Example

```json
{
  "summary":"...",
  "business_risk":"...",
  "recommended_action":"...",
  "review_priority":"HIGH",
  "approver":"Director - Hui Kumar"
}



Future Improvements:
OCR invoice extraction
SAP integration
Email approval workflow
Real-time notifications
Automatic payment scheduling