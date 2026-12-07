# Crystal Reports integration

The Linux Node.js server cannot author or execute SAP Crystal Reports directly. This project defines an optional Windows bridge while preserving the existing PDFKit and CSV endpoints.

The deployment owner must provide a Windows VM or Windows Server with an approved SAP Crystal Reports runtime/SDK, a licensed genuine `.rpt` file, and an authenticated HTTP service. The first recommended report is `DonorInformation.rpt`, based on the existing `users` and `donor_profiles` MySQL tables.

The Windows service must load the `.rpt`, apply filters, configure the MySQL connection through the approved Crystal database driver/ODBC DSN, and export PDF bytes. Its contract is:

```http
POST /render
Authorization: Bearer <service-token>
Content-Type: application/json
Accept: application/pdf

{"reportKey":"donors","filters":{"from":"2026-01-01","to":"2026-12-31","bloodGroup":"O+"}}
```

It must return `200 application/pdf`, reject unknown reports and invalid filters, and keep MySQL credentials off the Flutter client.

Configure only the backend with:

```env
CRYSTAL_REPORT_SERVICE_URL=http://windows-crystal-host:8080
CRYSTAL_REPORT_SERVICE_TOKEN=<strong-secret>
CRYSTAL_REPORT_TIMEOUT_MS=30000
```

The Node endpoint is `GET /api/reports/:key/crystal-pdf`. It reuses admin authorization and filter validation. Flutter opens it from the existing admin report screen.

This repository intentionally does not contain a fabricated `.rpt`, and no Windows Crystal runtime is available in the Linux environment. Crystal Reports remains incomplete until the Windows service, genuine `.rpt`, MySQL driver, licensing/runtime dependencies, and an end-to-end PDF export are supplied and tested.
