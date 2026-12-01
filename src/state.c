/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   state.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	is_stopped(t_sim *sim)
{
	int	stopped;

	pthread_mutex_lock(&sim->state_lock);
	stopped = sim->stop;
	pthread_mutex_unlock(&sim->state_lock);
	return (stopped);
}

static void	set_stop(t_sim *sim)
{
	pthread_mutex_lock(&sim->state_lock);
	sim->stop = 1;
	pthread_mutex_unlock(&sim->state_lock);
}

void	stop_and_wake(t_sim *sim)
{
	int	i;

	set_stop(sim);
	pthread_mutex_lock(&sim->queue_lock);
	i = 0;
	while (i < sim->cfg.coders)
	{
		pthread_cond_signal(&sim->coders[i].cond);
		i++;
	}
	pthread_mutex_unlock(&sim->queue_lock);
}
