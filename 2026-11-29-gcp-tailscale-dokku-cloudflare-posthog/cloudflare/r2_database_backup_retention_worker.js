const RETAINED_BACKUP_DAYS = 30;
const UPLOAD_SETTLE_TIME_MS = 60 * 60 * 1_000;
const R2_DELETE_BATCH_SIZE = 1_000;
// dokku's s3backup image appends .gpg when archive encryption is enabled
const DOKKU_ARCHIVE_NAME = /^postgres-[a-z0-9_-]+\.tgz(?:\.gpg)?$/;

function utcDay(timestamp) {
	return timestamp.toISOString().split("T")[0];
}

async function listBackupsByDay(bucket, prefix, settledBefore) {
	const backupsByDay = new Map();
	let cursor;

	do {
		const page = await bucket.list({ prefix, cursor });

		for (const { key, size, uploaded } of page.objects) {
			if (!DOKKU_ARCHIVE_NAME.test(key.slice(prefix.length))) continue;
			if (size === 0 || uploaded.getTime() > settledBefore) continue;

			const day = utcDay(uploaded);
			const keys = backupsByDay.get(day) ?? [];
			keys.push(key);
			backupsByDay.set(day, keys);
		}

		cursor = page.truncated ? page.cursor : undefined;
	} while (cursor);

	return backupsByDay;
}

export default {
	async scheduled(controller, { BACKUP_BUCKET, BACKUP_PREFIX }) {
		const { scheduledTime } = controller;
		// leave time for Dokku to remove any archive produced by a failed export
		const settledBefore = scheduledTime - UPLOAD_SETTLE_TIME_MS;
		const backupsByDay = await listBackupsByDay(
			BACKUP_BUCKET,
			BACKUP_PREFIX,
			settledBefore,
		);

		if (!backupsByDay.has(utcDay(new Date(scheduledTime)))) return;
		// each retained day contributes at least one settled backup
		if (backupsByDay.size <= RETAINED_BACKUP_DAYS) return;

		const obsoleteKeys = [...backupsByDay.keys()]
			.sort()
			.slice(0, -RETAINED_BACKUP_DAYS)
			.flatMap((day) => backupsByDay.get(day));

		for (let start = 0; start < obsoleteKeys.length; start += R2_DELETE_BATCH_SIZE) {
			const batch = obsoleteKeys.slice(start, start + R2_DELETE_BATCH_SIZE);
			await BACKUP_BUCKET.delete(batch);
		}
	},
};
