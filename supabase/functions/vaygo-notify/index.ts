// VAYGO transactional notifications via Resend.
// Deploy as a Supabase Edge Function named "vaygo-notify".
// Required secrets: RESEND_API_KEY, VAYGO_WEBHOOK_SECRET,
// VAYGO_FROM_EMAIL, VAYGO_OPERATIONS_EMAIL, SUPABASE_URL,
// SUPABASE_SERVICE_ROLE_KEY.
const env = (key: string) => Deno.env.get(key) ?? "";
const escapeHtml = (value: unknown) => String(value ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]!));
const money = (amount: unknown, currency: unknown) => {
  const n = Number(amount ?? 0);
  if (!Number.isFinite(n)) return String(amount ?? "");
  try { return new Intl.NumberFormat("en-US", {style:"currency",currency:String(currency||"USD").trim()}).format(n); }
  catch { return `${n.toFixed(2)} ${String(currency||"USD").trim()}`; }
};
async function send(to: string, subject: string, html: string) {
  if (!to) return;
  const response = await fetch("https://api.resend.com/emails", {
    method:"POST",
    headers:{Authorization:`Bearer ${env("RESEND_API_KEY")}`,"Content-Type":"application/json"},
    body:JSON.stringify({from:env("VAYGO_FROM_EMAIL"),to:[to],subject,html})
  });
  if (!response.ok) throw new Error(`Email provider returned ${response.status}: ${await response.text()}`);
}
async function bookingFor(id: string) {
  const response = await fetch(`${env("SUPABASE_URL")}/rest/v1/bookings?id=eq.${encodeURIComponent(id)}&select=booking_reference,customer_name,customer_email,status,payment_status,total,currency`, {
    headers:{apikey:env("SUPABASE_SERVICE_ROLE_KEY"),Authorization:`Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`}
  });
  if (!response.ok) throw new Error("Unable to load booking notification context");
  const rows = await response.json();
  return rows[0] ?? null;
}
Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed",{status:405});
  if (!env("RESEND_API_KEY") || !env("VAYGO_WEBHOOK_SECRET") || !env("VAYGO_FROM_EMAIL") || !env("VAYGO_OPERATIONS_EMAIL") || !env("SUPABASE_URL") || !env("SUPABASE_SERVICE_ROLE_KEY")) {
    return new Response("Notification secrets are not configured",{status:503});
  }
  if (req.headers.get("x-vaygo-webhook-secret") !== env("VAYGO_WEBHOOK_SECRET")) {
    return new Response("Unauthorized",{status:401});
  }
  try {
    const event = await req.json();
    const record = event.record ?? {};
    const old = event.old_record ?? {};
    const table = event.table;
    const type = event.type;
    if (table === "bookings" && type === "INSERT") {
      const ref = escapeHtml(record.booking_reference);
      const amount = money(record.total,record.currency);
      await send(record.customer_email,`VAYGO booking request received — ${record.booking_reference}`,
        `<h2>We received your booking request</h2><p>Hello ${escapeHtml(record.customer_name)},</p><p>Your request <strong>${ref}</strong> has been received and is pending review by the VAYGO team.</p><p>Total: <strong>${escapeHtml(amount)}</strong></p><p>We will contact you after checking availability with the local provider.</p>`);
      await send(env("VAYGO_OPERATIONS_EMAIL"),`New VAYGO booking request — ${record.booking_reference}`,
        `<h2>New booking request</h2><p>${ref} · ${escapeHtml(record.customer_name)} · ${escapeHtml(record.customer_email)}</p><p>${escapeHtml(amount)} · Status: pending</p>`);
    } else if (table === "bookings" && type === "UPDATE") {
      const changedStatus = old.status !== record.status;
      const changedPayment = old.payment_status !== record.payment_status;
      if (changedStatus || changedPayment) {
        const parts = [];
        if (changedStatus) parts.push(`Booking status: <strong>${escapeHtml(record.status)}</strong>`);
        if (changedPayment) parts.push(`Payment status: <strong>${escapeHtml(record.payment_status)}</strong>`);
        await send(record.customer_email,`VAYGO booking update — ${record.booking_reference}`,
          `<h2>Your VAYGO booking has been updated</h2><p>Hello ${escapeHtml(record.customer_name)},</p><p>Reference: <strong>${escapeHtml(record.booking_reference)}</strong></p><p>${parts.join("<br>")}</p><p>Contact the VAYGO team if you need assistance.</p>`);
      }
    } else if (table === "payment_submissions" && type === "INSERT") {
      const booking = await bookingFor(record.booking_id);
      if (booking) await send(env("VAYGO_OPERATIONS_EMAIL"),`Payment proof submitted — ${booking.booking_reference}`,
        `<h2>Payment proof awaiting review</h2><p>${escapeHtml(booking.booking_reference)} · ${escapeHtml(booking.customer_name)} · ${escapeHtml(booking.customer_email)}</p><p>Amount: ${escapeHtml(money(record.amount,record.currency))}</p><p>Transfer reference: ${escapeHtml(record.transfer_reference || "Not provided")}</p><p>Open VAYGO Admin to review the proof and verify the actual bank deposit.</p>`);
    } else if (table === "payment_submissions" && type === "UPDATE" && old.status !== record.status) {
      const booking = await bookingFor(record.booking_id);
      if (booking) await send(booking.customer_email,`VAYGO payment review — ${booking.booking_reference}`,
        `<h2>Your payment submission was reviewed</h2><p>Hello ${escapeHtml(booking.customer_name)},</p><p>Booking: <strong>${escapeHtml(booking.booking_reference)}</strong></p><p>Payment review status: <strong>${escapeHtml(record.status)}</strong></p><p>${record.status === "approved" ? "Your payment has been verified by VAYGO." : "Please contact VAYGO if you need help with your payment."}</p>`);
    }
    return Response.json({ok:true});
  } catch (error) {
    console.error("VAYGO notification error",error);
    return new Response("Notification delivery failed",{status:500});
  }
});
