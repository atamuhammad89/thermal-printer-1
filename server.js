const express = require("express");
const { execFile } = require("child_process");
const path = require("path");

const app = express();
app.use(express.json());

const PRINTER_NAME = "POS80";
const PORT = 5000;

function escposReceipt(data) {
  const lineWidth = 42;
  const hr = "-".repeat(lineWidth) + "\n";
  const label = (k, v) => String(k).padEnd(12, " ") + ": " + String(v ?? "") + "\n";

  let s = "";
  s += "\x1B\x40";
  s += "\x1B\x4D\x01"; // small font (Font B)
  s += "\x1B\x61\x01";
  s += "RECEIPT\n";
  s += "\x1B\x61\x00";
  s += hr;

  s += label("Order No", data.order_number);
  s += label("Time", data.Time);
  s += label("Type", data.order_type);
  s += label("Customer", data.cust_name);
  s += label("Items", data.items_list);
  s += label("Total", data.total);

  s += hr;
  s += "\n\n\n";
  s += "\x1D\x56\x41\x00";
  return s;
}

function printRaw(printerName, raw) {
  return new Promise((resolve, reject) => {
    const b64 = Buffer.from(raw, "binary").toString("base64");
    const script = path.join(process.cwd(), "print.ps1");

    execFile(
      "powershell.exe",
      ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, "-PrinterName", printerName, "-B64", b64],
      { maxBuffer: 1024 * 1024 },
      (err, stdout) => {
        let result;
        try {
          result = JSON.parse(String(stdout || "").trim());
        } catch {
          result = { success: false, code: "BAD_PS1_OUTPUT", message: "Could not parse print.ps1 output", raw: String(stdout || "") };
        }

        if (err || !result.success) return reject(result);
        return resolve(result);
      }
    );
  });
}

app.get("/health", (req, res) => res.json({ ok: true }));

app.post("/print", async (req, res) => {
  try {
    const raw = escposReceipt(req.body);
    await printRaw(PRINTER_NAME, raw);
    res.json({ success: true, code: "PRINT_OK", message: "Printed successfully" });
  } catch (e) {
    res.status(200).json({ success: false, code: "PRINT_FAILED", error: String(e.message || e) });
  }
});

app.listen(PORT, "0.0.0.0", () => console.log(`LISTENING on ${PORT}`));
