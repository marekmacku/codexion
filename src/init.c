/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   init.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <stdlib.h>
#include "codexion.h"

static int	alloc_tables(t_sim *sim)
{
	int	count;

	count = sim->cfg.coders;
	sim->coders = malloc(sizeof(t_coder) * count);
	sim->dongles = malloc(sizeof(t_dongle) * count);
	sim->queue.items = malloc(sizeof(t_request) * count);
	sim->spare = malloc(sizeof(t_request) * count);
	sim->reserved = malloc(sizeof(char) * count);
	return (sim->coders && sim->dongles && sim->queue.items
		&& sim->spare && sim->reserved);
}

static int	init_globals(t_sim *sim)
{
	if (pthread_mutex_init(&sim->print_lock, NULL))
		return (0);
	sim->globals_ready = 1;
	if (pthread_mutex_init(&sim->state_lock, NULL))
		return (0);
	sim->globals_ready = 2;
	if (pthread_mutex_init(&sim->queue_lock, NULL))
		return (0);
	sim->globals_ready = 3;
	return (1);
}

static void	seat_coder(t_sim *sim, int i)
{
	t_coder	*coder;
	int		right;

	coder = &sim->coders[i];
	right = (i + 1) % sim->cfg.coders;
	coder->id = i + 1;
	coder->first = i;
	coder->second = right;
	if (right < i)
	{
		coder->first = right;
		coder->second = i;
	}
	coder->last_start = 0;
	coder->compiles = 0;
	coder->deadline = 0;
	coder->granted = 0;
	coder->sim = sim;
}

int	init_sim(t_sim *sim)
{
	int	i;

	if (!alloc_tables(sim) || !init_globals(sim))
		return (0);
	i = 0;
	while (i < sim->cfg.coders)
	{
		seat_coder(sim, i);
		sim->dongles[i].held = 0;
		sim->dongles[i].free_at = 0;
		if (pthread_mutex_init(&sim->dongles[i].lock, NULL))
			return (0);
		sim->dongles_ready++;
		if (pthread_cond_init(&sim->coders[i].cond, NULL))
			return (0);
		sim->conds_ready++;
		i++;
	}
	return (1);
}

void	destroy_sim(t_sim *sim)
{
	while (sim->dongles_ready > 0)
	{
		sim->dongles_ready--;
		pthread_mutex_destroy(&sim->dongles[sim->dongles_ready].lock);
	}
	while (sim->conds_ready > 0)
	{
		sim->conds_ready--;
		pthread_cond_destroy(&sim->coders[sim->conds_ready].cond);
	}
	if (sim->globals_ready >= 3)
		pthread_mutex_destroy(&sim->queue_lock);
	if (sim->globals_ready >= 2)
		pthread_mutex_destroy(&sim->state_lock);
	if (sim->globals_ready >= 1)
		pthread_mutex_destroy(&sim->print_lock);
	free(sim->coders);
	free(sim->dongles);
	free(sim->queue.items);
	free(sim->spare);
	free(sim->reserved);
}
