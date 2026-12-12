# Upstream

jgrm is based on **Telegram for iOS**.

```text
Repository   TelegramMessenger/Telegram-iOS
Tag          release-13.5
Commit       4334a025cfdfcbf10ed5d98d5f07914797e7c19f
```

## Relationship to upstream

Official Telegram for iOS is the implementation and comparison baseline for jgrm's current release line.

jgrm is an independent application. It must not present itself as the official Telegram client, and builders should use their own Telegram API credentials and application identity.

## Comparing jgrm with Telegram

Each Stable jgrm source tag records the exact upstream Telegram tag and commit used as its base. The intended comparison is therefore:

```text
Official Telegram release-13.5
            ↕
jgrm Stable source tag
            ↕
corresponding released Stable IPA
```

Release-specific hashes are published only once the final Stable artifact and public source snapshot both exist.

## Upstream notices

Applicable upstream copyright and license notices must remain preserved in the corresponding public source tree. Third-party components retain their own notices and license terms.
