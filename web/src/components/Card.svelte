<script lang="ts">
	import type { Snippet } from 'svelte';

	let {
		bg = '#123456',
		border,
		children
	}: { bg?: string; border?: string; children?: Snippet } = $props();
</script>

<div class="card" style:--bg={bg} style:border>
	{@render children?.()}
</div>

<style>
	.card {
		border-radius: 2rem;
		background-color: var(--bg);
		height: 100%;
		padding: 1rem 2rem;
		flex: 0.5;
		/* Lets the card shrink inside a flex/grid parent instead of forcing its
		   content width onto the track. */
		min-width: 0;
	}

	@media (max-width: 640px) {
		.card {
			padding: 1rem 1.25rem;
			border-radius: 1.5rem;
		}
	}
</style>
