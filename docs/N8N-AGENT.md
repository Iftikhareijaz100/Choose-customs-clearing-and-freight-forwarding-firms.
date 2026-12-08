> **Update:** the website section is now a simple Free Days Check (it works fully in the browser, no agent needed). Your n8n agent is a separate step: it sends the same reminders to a client's team on WhatsApp before each date. The webhook design below still applies to that.

# Gaasify WhatsApp Desk Agent: n8n build guide

The website section "Paste a client's WhatsApp message" already works in sample mode.
When you put your n8n webhook URL in `index.html` at `const AGENT={url:""}`, the page sends every message to n8n and shows the real answer.
If n8n fails or replies in the wrong shape, the page falls back to sample mode on its own.

## 1. What the page sends (POST, JSON)

```json
{
  "message": "Salam bhai, MSC ka container aa gaya hai. BL MEDU7845123 ...",
  "free_days": 7,
  "today": "2026-12-08"
}
```

## 2. What n8n must send back (JSON)

```json
{
  "intent": "Wants to know when the container will clear, and wants to avoid demurrage.",
  "details": [["Shipping line", "MSC"], ["B/L number", "MEDU7845123"], ["Containers", "1 x 40 ft"], ["Goods", "Ceramic tiles"], ["Vessel arrived", "5 December"]],
  "docs": [["Commercial invoice", "ok", "Received"], ["Packing list", "wait", "Coming"], ["Bill of lading", "ask", "Ask client"]],
  "dates": [["Last free day", "11 December (3 days left)", "ok"], ["GD filing date to watch", "25 December (17 days left)", "ok"]],
  "reply": "Walaikum assalam. Shipment MEDU7845123 note kar li hai. ..."
}
```

- `docs` status: `ok` (green), `wait` (orange), `ask` (red). The third value is the label shown.
- `dates` level: `ok`, `warn`, `bad`.
- `reply` is required. Without it the page uses sample mode.

## 3. Workflow nodes

1. **Webhook** (POST, path `gaasify-desk`, respond "Using Respond to Webhook node").
2. **Code**: reject messages over 1,500 characters, and limit each IP address to about 10 requests an hour.
3. **Code**: work out the dates yourself, not with the AI. Last free day = arrival + free_days - 1. GD filing date = arrival + 20 days. Days left = date - today.
4. **AI node** (OpenAI, Claude or Gemini) with JSON output. System prompt below.
5. **Code**: merge the AI answer with the dates from step 3, and check the JSON shape.
6. **Respond to Webhook**: return the JSON. Set the header `Access-Control-Allow-Origin` to your domain.

## 4. System prompt (starting point)

> You help customs clearing and freight forwarding offices in Pakistan.
> You get one WhatsApp message from a client, often in Roman Urdu mixed with English.
> Return JSON only, in the given shape.
> intent: one or two plain English sentences on what the client wants.
> details: only facts written in the message (shipping line, B/L, container, GD number, goods, containers, arrival date). Never guess.
> docs: which papers are received, coming, or missing for this request.
> reply: a short, polite Roman Urdu reply the staff can send. Ask for what is missing.
> Never promise a clearance time, a duty amount or a customs result. Never give legal advice.

## 5. Rules to keep

- Do not save the messages. Visitors are told not to paste real client data, but some will.
- Keep it as a demo: no WeBOC or PSW logins, no real client files.
- Test with the three sample buttons, then with your own messy messages.
