# Salesforce → Oracle ERP Integration

**Prepared By:** Dhinesh Neela Thiraviam

---

# Overview

This repository contains the implementation and documentation for the integration between **Salesforce CRM** and **Oracle ERP**. The solution synchronizes Opportunity and related business data from Salesforce to Oracle ERP in near real time using a Node.js middleware application.

The integration is designed to eliminate manual data entry, improve data accuracy, and provide reliable synchronization between CRM and ERP systems.

---

# Business Objective

The integration automatically transfers Salesforce Opportunity information to Oracle ERP whenever predefined business events occur.

### Business Benefits

* Automated data synchronization
* Reduced manual effort
* Improved data consistency
* Faster quotation processing
* Audit-ready transaction logging
* Reliable error handling and retry capability

---

# System Architecture

```
+----------------+
|  Salesforce    |
| CRM Platform   |
+--------+-------+
         |
         | REST API
         |
+--------v-------+
| Node.js API    |
| Express Server |
+--------+-------+
         |
         | Oracle Driver
         |
+--------v-------+
| Oracle ERP DB  |
+----------------+
```

---

# Integration Flow

1. User creates or updates an Opportunity in Salesforce.
2. Opportunity reaches a configured business stage.
3. Apex Trigger/Batch executes.
4. Apex Handler prepares the integration payload.
5. Salesforce sends a REST request using a Named Credential.
6. Node.js middleware validates the request.
7. Middleware transforms the data.
8. Oracle stored procedures/queries insert or update records.
9. Oracle returns the response.
10. Middleware returns HTTP response.
11. Salesforce updates the synchronization status and integration logs.

---

# Opportunity Stages Supported

* Ready to Quote
* Quoted
* Negotiation
* Deferred
* Closed Won
* Closed Lost

---

# Payload Structure

The integration sends hierarchical JSON containing:

* Opportunity
* Account
* Contact
* Products
* Opportunity Line Items
* Quotes
* Cost Sheets
* Pricing Information
* Sales Details

---

# Technology Stack

| Component       | Technology       |
| --------------- | ---------------- |
| CRM             | Salesforce       |
| Middleware      | Node.js          |
| Framework       | Express.js       |
| Database Driver | node-oracledb    |
| ERP             | Oracle Database  |
| Authentication  | Named Credential |
| Deployment      | PM2              |
| Version Control | Git              |

---

# API Endpoints

## POST /api/data

Used to send Opportunity data from Salesforce to Oracle ERP.

### Request

```
POST /api/data
Content-Type: application/json
```

### Response

```
200 OK
```

or

```
500 Internal Server Error
```

---

## GET /api/data

Health check endpoint.

Returns service availability status.

---

# Oracle Integration

The middleware performs:

* Insert operations
* Update operations
* Upsert logic
* Transaction management
* Commit/Rollback handling

Target tables and stored procedures are maintained within the Oracle ERP environment.

---

# Error Handling

## Salesforce

* Updates Sync Status
* Stores Error Message
* Creates Integration Logs

## Middleware

* Request validation
* Exception handling
* Database rollback
* HTTP status codes
* Server logging

---

# Security

The integration follows secure communication practices.

* HTTPS/secured network communication
* Salesforce Named Credentials
* Environment variables
* Least-privilege database access
* Controlled server access
* No credentials stored in source code

> **Note:** Credentials, VPN information, server passwords, and database passwords are intentionally excluded from this repository and must be managed securely.

---

# Environment Configuration

Create a `.env` file (not committed to Git):

```
PORT=

ORACLE_HOST=
ORACLE_PORT=
ORACLE_SERVICE=
ORACLE_USER=
ORACLE_PASSWORD=

API_SECRET=
```

---

# Repository Structure

```
oracle-integration/

├── README.md
├── docs/
│   ├── Architecture.md
│   ├── Deployment.md
│   ├── API.md
│   └── Troubleshooting.md
│
├── middleware/
│   ├── controllers/
│   ├── routes/
│   ├── services/
│   ├── config/
│   └── app.js
│
├── salesforce/
│   ├── Apex/
│   ├── NamedCredentials/
│   └── Metadata/
│
├── postman/
│
└── scripts/
```

---

# Deployment

1. Clone the repository.
2. Install dependencies.
3. Configure environment variables.
4. Start the Node.js service.
5. Verify the health endpoint.
6. Execute Salesforce integration testing.

---

# Process Management

The middleware is managed using PM2.

Typical operations include:

* Start service
* Stop service
* Restart service
* Monitor logs

---

# Rollback Strategy

In case of deployment failure:

1. Stop the current service.
2. Restore the previous build.
3. Restart the middleware.
4. Validate the health endpoint.
5. Reprocess failed Salesforce transactions if required.

---

# Monitoring

Recommended monitoring includes:

* PM2 process status
* API response times
* Integration success rate
* Oracle database connectivity
* Salesforce integration logs
* Middleware error logs

---

# Logging

Application logs capture:

* Request received
* Payload validation
* Database execution
* Response status
* Exception details
* Processing duration

---

# Future Enhancements

* Queue-based processing
* Retry framework
* Email notifications
* Dashboard monitoring
* API authentication enhancements
* Performance optimization

---

# Contributing

Follow the organization's Git workflow:

* Feature branches
* Pull Requests
* Code Reviews
* Testing before merge

---

# License

Internal Enterprise Project.

This repository contains proprietary integration components developed for Salesforce and Oracle ERP integration and is intended for authorized organizational use only.
