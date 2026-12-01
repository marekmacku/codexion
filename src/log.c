/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   log.c                                              :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <stdio.h>
#include "codexion.h"

void	print_line(long timestamp, int id, char *msg)
{
	printf("%ld %d %s\n", timestamp / 1000, id, msg);
}

long	log_state(t_coder *coder, char *msg)
{
	t_sim	*sim;
	long	now;

	sim = coder->sim;
	now = -1;
	pthread_mutex_lock(&sim->print_lock);
	if (!is_stopped(sim))
	{
		now = sim_time(sim);
		print_line(now, coder->id, msg);
	}
	pthread_mutex_unlock(&sim->print_lock);
	return (now);
}

long	log_compile_start(t_coder *coder)
{
	t_sim	*sim;
	long	now;

	sim = coder->sim;
	pthread_mutex_lock(&sim->print_lock);
	pthread_mutex_lock(&sim->state_lock);
	now = sim_time(sim);
	if (sim->stop || now - coder->last_start >= sim->cfg.burnout)
		now = -1;
	else
	{
		coder->last_start = now;
		print_line(now, coder->id, MSG_TAKEN);
		print_line(now, coder->id, MSG_TAKEN);
		print_line(now, coder->id, MSG_COMPILE);
	}
	pthread_mutex_unlock(&sim->state_lock);
	pthread_mutex_unlock(&sim->print_lock);
	return (now);
}

long	log_compile_end(t_coder *coder)
{
	t_sim	*sim;
	long	now;

	sim = coder->sim;
	now = -1;
	pthread_mutex_lock(&sim->print_lock);
	pthread_mutex_lock(&sim->state_lock);
	coder->compiles++;
	if (!sim->stop)
	{
		now = sim_time(sim);
		print_line(now, coder->id, MSG_DEBUG);
	}
	if (coder->compiles == sim->cfg.required)
		sim->finished++;
	if (sim->finished == sim->cfg.coders)
		sim->stop = 1;
	pthread_mutex_unlock(&sim->state_lock);
	pthread_mutex_unlock(&sim->print_lock);
	return (now);
}
