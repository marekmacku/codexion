/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   coder.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static int	take_dongles(t_coder *coder)
{
	t_sim	*sim;
	int		granted;

	sim = coder->sim;
	pthread_mutex_lock(&sim->queue_lock);
	enqueue_request(sim, coder);
	arbitrate(sim);
	while (!coder->granted && !is_stopped(sim))
		pthread_cond_wait(&sim->queue_cond, &sim->queue_lock);
	granted = coder->granted;
	coder->granted = 0;
	pthread_mutex_unlock(&sim->queue_lock);
	return (granted);
}

static void	put_back(t_sim *sim, int index)
{
	t_dongle	*dongle;

	dongle = &sim->dongles[index];
	pthread_mutex_lock(&dongle->lock);
	dongle->held = 0;
	dongle->free_at = sim_time(sim) + sim->cfg.cooldown;
	pthread_mutex_unlock(&dongle->lock);
}

static long	run_compile(t_coder *coder)
{
	t_sim	*sim;
	long	start;
	long	debug_start;

	sim = coder->sim;
	debug_start = -1;
	start = log_compile_start(coder);
	if (start >= 0 && sleep_until(sim, start + sim->cfg.compile))
		debug_start = log_compile_end(coder);
	put_back(sim, coder->first);
	put_back(sim, coder->second);
	return (debug_start);
}

void	*coder_routine(void *arg)
{
	t_coder	*coder;
	t_sim	*sim;
	long	start;

	coder = (t_coder *)arg;
	sim = coder->sim;
	while (take_dongles(coder))
	{
		start = run_compile(coder);
		if (start < 0 || !sleep_until(sim, start + sim->cfg.debug))
			return (NULL);
		start = log_state(coder, MSG_REFACTOR);
		if (start < 0 || !sleep_until(sim, start + sim->cfg.refactor))
			return (NULL);
	}
	return (NULL);
}
