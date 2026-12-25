# Rice Mill Payroll & Wage Manager — User Guide

## 1. Daily Mill Operations
1. **Master Rate Card (`Rate Card`):**
   - Review or update the 5 pre-populated work categories (e.g., *Unloading paddy (standard)*, *Loading rice*).
   - Updating a rate never changes historical daily entries because each entry stores an immutable rate snapshot.
2. **Worker Roster (`Workers`):**
   - 36 editable workers (`W-01` to `W-36`) are pre-loaded.
   - Set **Joining Date**, optional **Leaving Date**, and `Active` / `Inactive` status.
3. **Daily Work Entry (`Daily Entry`):**
   - Select the date, pick a **Work Type**, type **Bags** (and optional truck/remark), and press `Enter` or click **Add Row**.
   - Line totals and the **Daily Grand Total** update live in exact ₹.paise.
4. **Daily Attendance & Wage Distribution (`Attendance`):**
   - Click **Mark All Present** to mark all eligible active workers `Present` in one click, then toggle exceptions to `Absent` or `No Work`.
   - Missing records stay `Not Recorded` (never auto-treated as `Absent`).
   - Click **Finalize Day** once all eligible workers are recorded.
5. **Advances & Adjustments (`Advances & Ledger`):**
   - Record worker **Advances**, **Deductions**, **Bonuses**, or **Allowances**.
6. **Payroll & Settlements (`Payroll & Settlements`):**
   - Choose any custom `From Date` – `To Date` or quick preset (*Last 7 Days*, *1st–15th*, etc.).
   - Click **Statement** to view/print a worker's individual payslip, or **Settle** to record Cash/UPI/Bank payments.
   - Overlapping date ranges automatically exclude already-settled days.
   - Partial payments carry forward the exact remaining balance into the next cycle.
   - Export to **Excel (`.xlsx`)**, **CSV**, **Master PDF**, or **Bulk Payslips PDF**.
7. **Backup, Restore & Clear Sample Data (`Backup & Settings`):**
   - Before going live, click **Clear Sample Data / Start Fresh** to remove the 6 days of evaluation data while keeping your Rate Card and Workers.
   - Configure a local/USB backup folder for automatic daily backups and manual backups.
   - Use **Check for Updates (GitHub)** whenever connected to the internet to check for newer `.exe` releases.
