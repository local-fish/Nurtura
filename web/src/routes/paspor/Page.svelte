<script lang="ts">
	import { Temporal } from '@js-temporal/polyfill';
	import Icon from '$src/components/Icon.svelte';
	import Button from '$src/components/Button.svelte';
	import { listVaccines, completeVaccine, type Patient, type VaccineStatus } from '$src/lib/api';

	let { patient, onchanged = () => {} }: { patient: Patient; onchanged?: () => void } = $props();

	type Filter = 'semua' | 'belum' | 'selesai';

	/** One age milestone of the schedule, with every dose due at that age. */
	interface Group {
		months: number;
		label: string;
		due: string;
		items: VaccineStatus[];
		status: 'completed' | 'overdue' | 'upcoming';
	}

	const STATUS_LABEL: Record<VaccineStatus['status'], string> = {
		completed: 'Selesai',
		overdue: 'Terlambat',
		upcoming: 'Akan datang'
	};

	const dateFmt = new Intl.DateTimeFormat('id-ID', {
		day: 'numeric',
		month: 'long',
		year: 'numeric'
	});

	let vaccines: VaccineStatus[] = $state([]);
	let ageMonths = $state(0);
	let loading = $state(true);
	let error = $state('');
	let marking = $state(0);
	let filter: Filter = $state('semua');

	async function load() {
		loading = true;
		error = '';
		try {
			const res = await listVaccines(patient.id);
			vaccines = res.vaccines;
			ageMonths = res.age_months;
		} catch (e) {
			error = e instanceof Error ? e.message : 'Gagal memuat paspor imunisasi';
		} finally {
			loading = false;
		}
	}

	$effect(() => {
		// Re-fetch when the selected child changes.
		void patient.id;
		load();
	});

	async function markDone(v: VaccineStatus) {
		marking = v.vaccine_id;
		error = '';
		try {
			await completeVaccine(patient.id, v.vaccine_id);
			const res = await listVaccines(patient.id);
			vaccines = res.vaccines;
			ageMonths = res.age_months;
			// Let the dashboard's "imunisasi berikutnya" card catch up.
			onchanged();
		} catch (e) {
			error = e instanceof Error ? e.message : 'Gagal menandai imunisasi';
		} finally {
			marking = 0;
		}
	}

	/** 0 -> "Lahir", then months until a round year reads better as years. */
	function ageLabel(months: number): string {
		if (months === 0) return 'Lahir';
		if (months < 12) return `${months} bulan`;
		const years = Math.floor(months / 12);
		const rest = months % 12;
		return rest === 0 ? `${years} tahun` : `${years} tahun ${rest} bulan`;
	}

	function dueDate(months: number): string {
		const dob = Temporal.PlainDate.from(patient.date_of_birth);
		return dateFmt.format(new Date(dob.add({ months }).toString()));
	}

	const done = $derived(vaccines.filter((v) => v.completed).length);
	const overdue = $derived(vaccines.filter((v) => v.status === 'overdue').length);
	const upcoming = $derived(vaccines.filter((v) => v.status === 'upcoming').length);
	const percent = $derived(vaccines.length ? Math.round((done / vaccines.length) * 100) : 0);

	const visible = $derived(
		vaccines.filter((v) =>
			filter === 'selesai' ? v.completed : filter === 'belum' ? !v.completed : true
		)
	);

	/** Doses collapsed into age milestones — the timeline's rows. */
	const groups = $derived.by(() => {
		const byAge: Record<number, VaccineStatus[]> = {};
		for (const v of visible) {
			(byAge[v.recommended_age_months] ??= []).push(v);
		}
		return Object.keys(byAge)
			.map(Number)
			.sort((a, b) => a - b)
			.map((months): Group => {
				const items = byAge[months];
				const status = items.every((i) => i.completed)
					? 'completed'
					: items.some((i) => i.status === 'overdue')
						? 'overdue'
						: 'upcoming';
				return { months, label: ageLabel(months), due: dueDate(months), items, status };
			});
	});

	/** First milestone still open — anchors the "kamu di sini" marker. */
	const nextOpen = $derived(groups.find((g) => g.status !== 'completed')?.months ?? null);
</script>

<section class="paspor">
	<div class="col">
		<div class="panel overview">
			<header class="ov-head">
				<div>
					<h2>Paspor imunisasi {patient.name}</h2>
					<p class="sub">
						Usia {ageLabel(ageMonths)} · {vaccines.length} dosis terjadwal
					</p>
				</div>
				<div class="ring" style:--pct={`${percent}`}>
					<span>{percent}%</span>
				</div>
			</header>

			<div class="stats">
				<div class="stat">
					<span class="s-num">{done}</span>
					<span class="s-label">Selesai</span>
				</div>
				<div class="stat" class:alert={overdue > 0}>
					<span class="s-num">{overdue}</span>
					<span class="s-label">Terlambat</span>
				</div>
				<div class="stat">
					<span class="s-num">{upcoming}</span>
					<span class="s-label">Akan datang</span>
				</div>
			</div>

			<div class="bar" role="img" aria-label={`${done} dari ${vaccines.length} dosis selesai`}>
				<span style:width={`${percent}%`}></span>
			</div>
		</div>

		<div class="panel">
			<div class="toolbar">
				<h3>Lini masa</h3>
				<div class="tabs" role="tablist" aria-label="Saring dosis">
					{#each ['semua', 'belum', 'selesai'] as f (f)}
						<button
							role="tab"
							aria-selected={filter === f}
							class:active={filter === f}
							onclick={() => (filter = f as Filter)}
						>
							{f === 'semua' ? 'Semua' : f === 'belum' ? 'Belum selesai' : 'Selesai'}
						</button>
					{/each}
				</div>
			</div>

			{#if loading}
				<div class="state">Memuat paspor imunisasi...</div>
			{:else if error}
				<div class="state error">{error}</div>
			{:else if groups.length === 0}
				<div class="state">
					{filter === 'selesai'
						? 'Belum ada dosis yang ditandai selesai.'
						: filter === 'belum'
							? 'Semua dosis terjadwal sudah selesai.'
							: 'Belum ada jadwal imunisasi.'}
				</div>
			{:else}
				<ol class="timeline">
					{#each groups as g (g.months)}
						<li class:next={g.months === nextOpen}>
							<span
								class="node"
								class:completed={g.status === 'completed'}
								class:overdue={g.status === 'overdue'}
							>
								{#if g.status === 'completed'}
									<Icon name="check" size={13} />
								{/if}
							</span>
							<div class="entry">
								<div class="entry-head">
									<strong>{g.label}</strong>
									<span class="when">{g.due}</span>
								</div>
								<ul class="doses">
									{#each g.items as v (v.vaccine_id)}
										<li class="dose" class:is-done={v.completed}>
											<div class="dose-main">
												<span class="dose-name">{v.name}</span>
												<span class="dose-no">Dosis {v.dose_number}</span>
											</div>
											<div class="dose-side">
												<span class="chip {v.status}">{STATUS_LABEL[v.status]}</span>
												{#if v.completed && v.completed_at}
													<span class="when">{dateFmt.format(new Date(v.completed_at))}</span>
												{:else}
													<Button
														fill={false}
														loading={marking === v.vaccine_id}
														disabled={marking !== 0}
														style="font-size: 0.8rem; height: 36px"
														onclick={() => markDone(v)}
													>
														Tandai selesai
													</Button>
												{/if}
											</div>
										</li>
									{/each}
								</ul>
							</div>
						</li>
					{/each}
				</ol>
			{/if}
		</div>
	</div>

	<aside class="rail">
		<div class="status" class:warn={overdue > 0}>
			<span class="status-icon"><Icon name="shield-check" size={20} /></span>
			{#if loading}
				<h3>Memuat status</h3>
			{:else if overdue > 0}
				<h3>{overdue} dosis terlambat</h3>
				<p>
					Beberapa imunisasi {patient.name} sudah melewati usia yang dianjurkan. Hubungi posyandu atau
					tenaga kesehatan untuk menyusulkannya.
				</p>
			{:else if done === vaccines.length && vaccines.length > 0}
				<h3>Imunisasi lengkap</h3>
				<p>Semua dosis terjadwal untuk {patient.name} sudah ditandai selesai.</p>
			{:else}
				<h3>Imunisasi sesuai jadwal</h3>
				<p>Tidak ada dosis yang terlambat. Lanjutkan sesuai lini masa di samping.</p>
			{/if}
		</div>

		<div class="panel small">
			<div class="checkup">
				<span class="cal"><Icon name="calendar" size={18} /></span>
				<div>
					<h4>Dosis berikutnya</h4>
					{#if nextOpen !== null}
						{@const g = groups.find((x) => x.months === nextOpen)!}
						<p class="sub">{g.items.map((i) => i.name).join(', ')}</p>
						<p class="sub">{g.label} · {g.due}</p>
					{:else}
						<p class="sub">Tidak ada dosis yang tertunda.</p>
					{/if}
				</div>
			</div>
		</div>
	</aside>
</section>

<style>
	.paspor {
		display: grid;
		grid-template-columns: minmax(0, 2.4fr) minmax(280px, 1fr);
		gap: 24px;
		padding: 1rem;
	}

	.col {
		display: flex;
		flex-direction: column;
		gap: 20px;
		min-width: 0;
	}

	.panel {
		padding: 20px 24px;
		border-radius: 1.5rem;
		border: 1px solid var(--teal-100);
		background: var(--surface);
	}
	.panel.small {
		padding: 18px 20px;
	}

	h2 {
		margin: 0;
		font-size: 1.1rem;
		font-weight: 800;
	}
	h3 {
		margin: 0;
		font-size: 1rem;
		font-weight: 800;
	}
	.sub {
		margin: 4px 0 0;
		font-size: 0.8rem;
		color: var(--ink-soft);
	}

	.ov-head {
		display: flex;
		justify-content: space-between;
		align-items: flex-start;
		gap: 16px;
	}

	/* conic-gradient ring instead of an SVG arc — no extra markup, and the
	   percentage is driven straight off --pct. */
	.ring {
		flex-shrink: 0;
		display: grid;
		place-items: center;
		width: 68px;
		height: 68px;
		border-radius: 50%;
		background: conic-gradient(var(--teal-600) calc(var(--pct) * 1%), var(--teal-100) 0);
	}
	.ring span {
		display: grid;
		place-items: center;
		width: 52px;
		height: 52px;
		border-radius: 50%;
		background: var(--surface);
		font-size: 0.85rem;
		font-weight: 800;
		color: var(--teal-700);
	}

	.stats {
		display: grid;
		grid-template-columns: repeat(3, minmax(0, 1fr));
		gap: 12px;
		margin: 20px 0 16px;
	}
	.stat {
		display: grid;
		gap: 2px;
		padding: 14px 16px;
		border-radius: 14px;
		background: var(--mint-50);
		border: 1px solid var(--teal-100);
	}
	.stat.alert {
		background: #fbeaea;
		border-color: #f0d3d3;
	}
	.stat.alert .s-num {
		color: var(--err);
	}
	.s-num {
		font-size: 1.5rem;
		font-weight: 800;
		line-height: 1.1;
		color: var(--teal-700);
	}
	.s-label {
		font-size: 0.78rem;
		color: var(--ink-soft);
	}

	.bar {
		height: 8px;
		border-radius: 999px;
		background: var(--teal-100);
		overflow: hidden;
	}
	.bar span {
		display: block;
		height: 100%;
		border-radius: 999px;
		background: var(--teal-600);
		transition: width 0.25s ease;
	}

	.toolbar {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 12px;
		margin-bottom: 20px;
	}
	.tabs {
		display: flex;
		gap: 8px;
	}
	.tabs button {
		padding: 8px 14px;
		border: 1px solid var(--line);
		border-radius: 999px;
		background: var(--surface);
		color: var(--ink-soft);
		font-size: 0.82rem;
		font-weight: 600;
		cursor: pointer;
	}
	.tabs button.active {
		background: var(--teal-700);
		border-color: var(--teal-700);
		color: #fff;
	}

	.state {
		display: grid;
		place-content: center;
		min-height: 180px;
		padding: 1rem;
		color: var(--ink-soft);
		font-size: 0.9rem;
		text-align: center;
	}
	.state.error {
		color: var(--err);
	}

	.timeline {
		list-style: none;
		margin: 0;
		padding: 0;
		display: grid;
		gap: 4px;
	}
	.timeline > li {
		position: relative;
		display: grid;
		grid-template-columns: 22px minmax(0, 1fr);
		gap: 16px;
		padding-bottom: 20px;
	}
	/* The rail is drawn per-row so it stops cleanly at the last milestone. */
	.timeline > li:not(:last-child)::before {
		content: '';
		position: absolute;
		left: 10px;
		top: 24px;
		bottom: 0;
		width: 2px;
		background: var(--teal-100);
	}

	.node {
		display: grid;
		place-items: center;
		width: 22px;
		height: 22px;
		margin-top: 2px;
		border-radius: 50%;
		border: 2px solid var(--teal-100);
		background: var(--surface);
		color: #fff;
	}
	.node.completed {
		background: var(--teal-600);
		border-color: var(--teal-600);
	}
	.node.overdue {
		background: var(--err);
		border-color: var(--err);
	}

	.entry {
		min-width: 0;
	}
	.entry-head {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 10px;
	}
	.entry-head strong {
		font-size: 0.95rem;
		font-weight: 800;
	}
	.next .entry-head strong {
		color: var(--teal-700);
	}
	.when {
		font-size: 0.78rem;
		color: var(--ink-soft);
	}

	.doses {
		list-style: none;
		margin: 10px 0 0;
		padding: 0;
		display: grid;
		gap: 8px;
	}
	.dose {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 12px;
		padding: 12px 14px;
		border: 1px solid var(--line);
		border-radius: 12px;
		background: var(--surface);
	}
	.dose.is-done {
		background: var(--mint-50);
	}
	.dose-main {
		display: grid;
		gap: 2px;
		min-width: 0;
	}
	.dose-name {
		font-size: 0.9rem;
		font-weight: 700;
	}
	.dose-no {
		font-size: 0.75rem;
		color: var(--ink-soft);
	}
	.dose-side {
		display: flex;
		align-items: center;
		gap: 10px;
	}

	.chip {
		padding: 5px 10px;
		border-radius: 999px;
		font-size: 0.72rem;
		font-weight: 700;
		white-space: nowrap;
	}
	.chip.completed {
		background: var(--mint-100);
		color: var(--teal-700);
	}
	.chip.overdue {
		background: #fbeaea;
		color: var(--err);
	}
	.chip.upcoming {
		background: var(--mint-50);
		color: var(--ink-soft);
		border: 1px solid var(--line);
	}

	/* The mark-done control is the shared Button, styled to match the same
	   action on the input page. */
	.dose-side :global(.btn) {
		border: 1px solid var(--teal-100);
		white-space: nowrap;
		/* The shared Button's 1.25rem side padding is more than this row can
		   spare next to a status chip. */
		padding: 0 0.9rem;
	}

	.rail {
		display: flex;
		flex-direction: column;
		gap: 20px;
		min-width: 0;
	}

	.status {
		padding: 22px;
		border-radius: 1.5rem;
		background: #5f8d79;
		color: #fff;
	}
	.status.warn {
		background: #b4603f;
	}
	.status-icon {
		display: grid;
		place-items: center;
		width: 40px;
		height: 40px;
		margin-bottom: 14px;
		border-radius: 50%;
		background: rgb(255 255 255 / 0.18);
	}
	.status h3 {
		font-size: 1.05rem;
		line-height: 1.3;
	}
	.status p {
		margin: 10px 0 0;
		font-size: 0.82rem;
		line-height: 1.5;
		color: rgb(255 255 255 / 0.85);
	}

	h4 {
		font-size: 0.95rem;
		font-weight: 700;
	}

	.checkup {
		display: flex;
		gap: 12px;
		align-items: flex-start;
	}
	.cal {
		display: grid;
		place-items: center;
		flex-shrink: 0;
		width: 36px;
		height: 36px;
		border-radius: 10px;
		background: var(--mint-100);
		color: var(--teal-700);
	}
	@media (max-width: 1100px) {
		.paspor {
			grid-template-columns: 1fr;
		}
	}
	@media (max-width: 640px) {
		.panel {
			padding: 18px 16px;
		}
		.toolbar {
			align-items: stretch;
		}
		.tabs {
			flex-wrap: wrap;
		}
		/* Three stat tiles stay on one row — they are short enough that stacking
		   just pushes the timeline off the first screen. */
		.stats {
			gap: 8px;
			margin: 16px 0 14px;
		}
		.stat {
			padding: 10px 10px;
		}
		.s-num {
			font-size: 1.2rem;
		}
		.s-label {
			font-size: 0.7rem;
		}
		/* The dose row runs name | status | button; at this width that trio
		   overflows, so the status and action drop onto their own line. */
		.dose {
			flex-direction: column;
			align-items: stretch;
			gap: 10px;
		}
		.dose-side {
			justify-content: space-between;
			/* Below ~340px the chip and the button no longer fit side by side, so
			   the button drops to its own full-width line. */
			flex-wrap: wrap;
		}
		.dose-side :global(.btn) {
			flex: 1 1 auto;
		}
		.timeline > li {
			grid-template-columns: 18px minmax(0, 1fr);
			gap: 12px;
		}
		.timeline > li:not(:last-child)::before {
			left: 8px;
		}
		.node {
			width: 18px;
			height: 18px;
		}
	}

	@media (max-width: 380px) {
		.stats {
			grid-template-columns: minmax(0, 1fr);
		}
	}
</style>
