/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   arbiter.c                                          :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <string.h>
#include "codexion.h"

static int	is_urgent(t_sim *sim, t_coder *coder, long now)
{
	return (coder->deadline - now
		< sim->cfg.compile + sim->cfg.cooldown + URGENT_MARGIN_US);
}

static int	try_grant(t_sim *sim, t_coder *coder, long now)
{
	t_dongle	*low;
	t_dongle	*high;
	int			ok;

	if (coder->first == coder->second || sim->reserved[coder->first]
		|| sim->reserved[coder->second])
		return (0);
	low = &sim->dongles[coder->first];
	high = &sim->dongles[coder->second];
	pthread_mutex_lock(&low->lock);
	pthread_mutex_lock(&high->lock);
	ok = (!low->held && !high->held
			&& now >= low->free_at && now >= high->free_at);
	if (ok)
	{
		low->held = 1;
		high->held = 1;
		coder->granted = 1;
	}
	pthread_mutex_unlock(&high->lock);
	pthread_mutex_unlock(&low->lock);
	return (ok);
}

static void	grant_pass(t_sim *sim, int count, long now, int urgent)
{
	t_coder	*coder;
	int		i;

	i = 0;
	while (i < count)
	{
		coder = sim->spare[i].coder;
		if (!coder->granted && is_urgent(sim, coder, now) == urgent)
		{
			if (!try_grant(sim, coder, now) && urgent)
			{
				sim->reserved[coder->first] = 1;
				sim->reserved[coder->second] = 1;
			}
		}
		i++;
	}
}

void	arbitrate(t_sim *sim)
{
	int		count;
	int		i;
	long	now;

	count = 0;
	while (sim->queue.size > 0)
	{
		sim->spare[count] = heap_pop(&sim->queue);
		count++;
	}
	memset(sim->reserved, 0, sim->cfg.coders);
	now = sim_time(sim);
	grant_pass(sim, count, now, 1);
	grant_pass(sim, count, now, 0);
	i = 0;
	while (i < count)
	{
		if (!sim->spare[i].coder->granted)
			heap_push(&sim->queue, sim->spare[i]);
		i++;
	}
	if (sim->queue.size < count)
		pthread_cond_broadcast(&sim->queue_cond);
}
