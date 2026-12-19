import postgres from "npm:postgres@3.4.5";

const respond = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

function darajaTimestamp() {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Nairobi",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  }).formatToParts(new Date());
  const value = (type: string) => parts.find((part) => part.type === type)?.value ?? "";
  return `${value("year")}${value("month")}${value("day")}${value("hour")}${value("minute")}${value("second")}`;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return respond({ error: "Method not allowed" }, 405);
  const dbUrl = Deno.env.get("SUPABASE_DB_URL");
  if (!dbUrl) return respond({ error: "Direct database runtime credential missing" }, 503);
  const sql = postgres(dbUrl, { ssl: "require", prepare: false, max: 1 });

  try {
    const payload = await req.json();
    const callback = payload?.Body?.stkCallback;
    const checkout = callback?.CheckoutRequestID;
    if (typeof checkout !== "string" || !checkout) {
      return respond({ error: "Checkout request reference is required" }, 400);
    }

    const payments = await sql`
      select id, status, amount_kes, order_id
      from public.payments
      where checkout_request_id = ${checkout}
      limit 1
    `;
    if (payments.length === 0) {
      return respond({ ResultCode: 0, ResultDesc: "Unknown request acknowledged" });
    }
    if (payments[0].status === "paid") {
      return respond({ ResultCode: 0, ResultDesc: "Already reconciled" });
    }

    const key = Deno.env.get("DARAJA_CONSUMER_KEY");
    const secret = Deno.env.get("DARAJA_CONSUMER_SECRET");
    const shortcode = Deno.env.get("DARAJA_SHORTCODE");
    const passkey = Deno.env.get("DARAJA_PASSKEY");
    if (!key || !secret || !shortcode || !passkey) {
      return respond({ error: "Daraja credentials missing" }, 503);
    }

    const host = Deno.env.get("DARAJA_ENV") === "production"
      ? "https://api.safaricom.co.ke"
      : "https://sandbox.safaricom.co.ke";
    const auth = await fetch(`${host}/oauth/v1/generate?grant_type=client_credentials`, {
      headers: { Authorization: `Basic ${btoa(`${key}:${secret}`)}` },
    });
    const authData = await auth.json();
    if (!auth.ok || typeof authData.access_token !== "string") {
      return respond({ error: "Payment provider verification failed" }, 502);
    }

    const ts = darajaTimestamp();
    const query = await fetch(`${host}/mpesa/stkpushquery/v1/query`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${authData.access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        BusinessShortCode: shortcode,
        Password: btoa(`${shortcode}${passkey}${ts}`),
        Timestamp: ts,
        CheckoutRequestID: checkout,
      }),
    });
    const statusData = await query.json();
    if (!query.ok || String(statusData.ResponseCode) !== "0") {
      return respond({ error: "Payment status could not be verified" }, 502);
    }

    const resultCode = statusData.ResultCode === undefined || statusData.ResultCode === null || statusData.ResultCode === ""
      ? null
      : Number(statusData.ResultCode);
    const items = Array.isArray(callback.CallbackMetadata?.Item)
      ? callback.CallbackMetadata.Item
      : [];
    const rawAmount = items.find((item: { Name?: string }) => item.Name === "Amount")?.Value;
    const callbackAmount = rawAmount === undefined || rawAmount === null ? null : Number(rawAmount);
    const providerResult = {
      query: statusData,
      callbackResultCode: callback.ResultCode ?? null,
      callbackAmount: Number.isInteger(callbackAmount) ? callbackAmount : null,
    };

    const reconciliation = await sql.begin(async (tx) => {
      await tx`select set_config('request.jwt.claim.role','service_role',true)`;
      const rows = await tx`
        select public.reconcile_mpesa_payment(
          ${checkout},
          ${resultCode},
          ${callbackAmount},
          ${providerResult}::jsonb
        ) as result
      `;
      return rows[0]?.result;
    });

    if (reconciliation === "verified") {
      await sql.begin(async (tx) => {
        await tx`select set_config('request.jwt.claim.role','service_role',true)`;
        await tx`select public.post_order_payment_ledger(${payments[0].order_id}::uuid)`;
      });
    }

    return respond({
      ResultCode: 0,
      ResultDesc: reconciliation === "verified" || reconciliation === "already_verified"
        ? "Payment verified"
        : "Payment status recorded for reconciliation",
    });
  } catch (error) {
    return respond({
      error: "Payment callback could not be reconciled",
      detail: error instanceof Error ? error.message : String(error),
    }, 500);
  } finally {
    await sql.end({ timeout: 5 });
  }
});
