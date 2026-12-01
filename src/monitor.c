/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   monitor.c                                          :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <unistd.h>
#include "codexion.h"

static int	burnout_found(t_sim *sim)
{
	long	now;
	int		i;
	int		found;

	pthread_mutex_lock(&sim->print_lock);
	pthread_mutex_lock(&sim->state_lock);
	now = sim_time(sim);
	i = 0;
	while (i < sim->cfg.coders
		&& now - sim->coders[i].last_start < sim->cfg.burnout)
		i++;
	found = (i < sim->cfg.coders);
	if (found && !sim->stop)
	{
		sim->stop = 1;
		print_line(now, sim->coders[i].id, MSG_BURNED);
	}
	found = (found || sim->stop);
	pthread_mutex_unlock(&sim->state_lock);
	pthread_mutex_unlock(&sim->print_lock);
	return (found);
}

static int	all_done(t_sim *sim)
{
	int	i;
	int	done;

	pthread_mutex_lock(&sim->state_lock);
	i = 0;
	while (i < sim->cfg.coders
		&& sim->coders[i].compiles >= sim->cfg.required)
		i++;
	done = (i == sim->cfg.coders);
	if (done)
		sim->stop = 1;
	pthread_mutex_unlock(&sim->state_lock);
	return (done);
}

void	*monitor_routine(void *arg)
{
	t_sim	*sim;

	sim = (t_sim *)arg;
	while (!burnout_found(sim) && !all_done(sim))
	{
		pthread_mutex_lock(&sim->queue_lock);
		arbitrate(sim);
		pthread_mutex_unlock(&sim->queue_lock);
		usleep(TICK_US);
	}
	stop_and_wake(sim);
	return (NULL);
}
