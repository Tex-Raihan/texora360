# Conversation (one-to-one staff chat): backend API

This is for the developer wiring the Merchant Dashboard's **Conversation** panel to backend2.

The panel has two screens:
- **The list.** One row per person: avatar, "Name (Role)", their latest message and how long ago it was sent.
- **The chat.** Opened by clicking a row. A header with the name and `GEAL-<id>`, a search box, the messages (text, images and files), and a composer.

Backend code:
- `models/direct_message.go`: the `direct_messages` table, created by AutoMigrate.
- `internal/directchat/`: the queries and validation.
- `controllers/direct_message_controller.go`: the handlers. They are registered in `routes/routes.go`.

Sample requests are in `endpoint_test/direct_messages.http`.

All routes are under `/api/v0.1`, need a staff token, and refuse supplier tokens with `403`. Errors use the usual envelope: `{"error":{"code","message"}}`.

---

## 1. The list: `GET /conversations`

The people the caller has chatted with, the one with the newest message first. The dashboard's `conversations` section is the first page of this list.

| Param | Meaning |
|---|---|
| `search` | part of the person's name, ignoring case |
| `limit` | rows per page. Default `20`, maximum `100` |
| `cursor` | the previous page's `nextCursor` |

```json
{
  "threads": 2, "unreadThreads": 1, "unread": 2,
  "items": [{
    "user": { "id": 265, "code": "GEAL-265", "name": "Mr. Hossain", "role": "Audit", "imageUrl": "https://..." },
    "messageCount": 12, "unreadCount": 2,
    "lastMessage": { "id": 88, "senderId": 265, "mine": false, "preview": "Reference site about...", "hasAttachments": false, "createdAt": "..." }
  }],
  "nextCursor": "ODc"
}
```

- `threads`, `unreadThreads` and `unread` count every conversation that matches `search`, not just this page.
- `preview` is the first 140 characters of the message, followed by `…` when cut. It is `""` for an attachment-only message, with `hasAttachments` true. Show "Photo" or "Attachment" in that case.
- `imageUrl` is `""` when the person has no photo.
- The role comes from `users.role`. `code` is `GEAL-` followed by the user id.
- `nextCursor` is left out on the last page.

## 2. The chat: `GET /conversations/:userId/messages`

The caller's messages with `:userId`, **newest first**. Reverse the list to draw it top-down, and use `nextCursor` to load older messages.

| Param | Meaning |
|---|---|
| `q` | only messages whose text contains it, ignoring case (the "Search conversation…" box) |
| `limit` | default `30`, maximum `100` |
| `cursor` | the previous page's `nextCursor` |

```json
{
  "user": { "id": 265, "code": "GEAL-265", "name": "Mr. Hossain", "role": "Audit", "imageUrl": "https://..." },
  "items": [{
    "id": 88, "senderId": 7, "recipientId": 265,
    "message": "Have you seen the updates on the new Figma features?",
    "attachments": [],
    "mine": true, "readAt": null, "createdAt": "..."
  }, {
    "id": 87, "senderId": 265, "recipientId": 7, "message": "",
    "attachments": [{ "url": "https://firebasestorage.../jacket.png", "name": "jacket.png", "contentType": "image/png", "size": 20480 }],
    "mine": false, "readAt": "...", "createdAt": "..."
  }],
  "nextCursor": "ODY"
}
```

- `user` fills the chat header.
- `mine` puts a bubble on the right.
- `readAt` on your own message means the other person has seen it.
- A `:userId` that is the caller returns `400`. One that does not exist, is deleted, or is a supplier returns `404 user_not_found`.

## 3. Send: `POST /conversations/:userId/messages`

```json
{ "message": "Also, the new design system analytics tool is a game changer!",
  "attachments": [{ "url": "https://...", "name": "jacket.png", "contentType": "image/png", "size": 20480 }] }
```

- `message` is trimmed and can be up to 4000 characters.
- `attachments` is optional, with at most 10 per message. Upload each file first with `POST /upload/firebase`, then send its URL. URLs must be `http(s)`.
- A message needs text, an attachment, or both. Otherwise the call returns `400 invalid_message`.
- Returns `201` with the message, in the same shape as an item in section 2.
- Sending is how a new conversation starts. There is nothing to create first.

## 4. Mark read: `POST /conversations/:userId/read`

Call this when the chat is opened, and again when a new message arrives while it is open. It marks everything `:userId` sent the caller as read.

- **Request:** no body.
- **Response:** `{ "userId": 265, "updated": 2, "readAt": "..." }`.

## 5. Live updates

These arrive on the caller's personal stream, `GET /events/notifications`, which the app already opens for the notification bell.

| Event | Sent to | Data |
|---|---|---|
| `direct_message.created` | the recipient, and the sender's other tabs | `{ "userId": <the other person>, "message": { ...section 2 item, mine from the receiver's side } }` |
| `direct_message.read` | the sender, when the recipient reads | `{ "userId": <who read>, "readAt": "..." }` |

On `direct_message.created`:
- If that person's chat is open, append the message and call mark read.
- Either way, move that row to the top of the list and update its preview and unread count.

## 6. Not included

- Online-presence dots: there is no presence tracking. Draw them as offline, or leave them out.
- Group chats, editing and deleting messages.
- A department field: the role shown is `users.role`.
