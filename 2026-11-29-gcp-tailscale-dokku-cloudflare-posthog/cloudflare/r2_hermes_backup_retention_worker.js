const RETAINED_BACKUP_DAYS = 30;
const BUCKET_LOCK_MS = 30 * 24 * 60 * 60 * 1_000;
const UPLOAD_SETTLE_TIME_MS = 60 * 60 * 1_000;
const R2_DELETE_BATCH_SIZE = 1_000;
// match hermes backup archives with or without client-side age encryption
const HERMES_ARCHIVE_NAME = /^hermes-backup-[a-z0-9_-]+\.zip(?:\.age)?$/i;

function utcDay(timestamp) {
	return timestamp.toISOString().split("T")[0];
}

async function listBackupsByDay(bucket, prefix, settledBefore) {
	const backupsByDay = new Map();
	let cursor;

	do {
		const page = await bucket.list({ prefix, cursor });

		for (const { key, size, uploaded } of page.objects) {
			if (!HERMES_ARCHIVE_NAME.test(key.slice(prefix.length))) continue;
			if (size === 0 || uploaded.getTime() > settledBefore) continue;

			const day = utcDay(uploaded);
			const entries = backupsByDay.get(day) ?? [];
			entries.push({ key, uploadedMs: uploaded.getTime() });
			backupsByDay.set(day, entries);
		}

		cursor = page.truncated ? page.cursor : undefined;
	} while (cursor);

	return backupsByDay;
}

async function prunePrefix(bucket, prefix, scheduledTime) {
	const settledBefore = scheduledTime - UPLOAD_SETTLE_TIME_MS;
	const unlockBefore = scheduledTime - BUCKET_LOCK_MS;
	const backupsByDay = await listBackupsByDay(bucket, prefix, settledBefore);

	if (!backupsByDay.has(utcDay(new Date(scheduledTime)))) return;
	if (backupsByDay.size <= RETAINED_BACKUP_DAYS) return;

	// skip objects whose 30-day R2 bucket lock has not expired yet so delete never hits 409
	const obsoleteKeys = [...backupsByDay.keys()]
		.sort()
		.slice(0, -RETAINED_BACKUP_DAYS)
		.flatMap((day) => backupsByDay.get(day))
		.filter(({ uploadedMs }) => uploadedMs <= unlockBefore)
		.map(({ key }) => key);

	for (let start = 0; start < obsoleteKeys.length; start += R2_DELETE_BATCH_SIZE) {
		const batch = obsoleteKeys.slice(start, start + R2_DELETE_BATCH_SIZE);
		await bucket.delete(batch);
	}
}

export default {
	async scheduled(controller, { BACKUP_BUCKET, BACKUP_PREFIXES }) {
		const prefixes = BACKUP_PREFIXES.split(",")
			.map((prefix) => prefix.trim())
			.filter(Boolean);

		for (const prefix of prefixes) {
			await prunePrefix(BACKUP_BUCKET, prefix, controller.scheduledTime);
		}
	},
};
