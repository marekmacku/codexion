/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   clock.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <sys/time.h>
#include <unistd.h>
#include "codexion.h"

long	now_us(void)
{
	struct timeval	tv;

	gettimeofday(&tv, NULL);
	return (tv.tv_sec * 1000000 + tv.tv_usec);
}

long	sim_time(t_sim *sim)
{
	return (now_us() - sim->start_us);
}

int	sleep_until(t_sim *sim, long target)
{
	long	left;

	left = target - sim_time(sim);
	while (left > 0 && !is_stopped(sim))
	{
		if (left > SLICE_US)
			left = SLICE_US;
		usleep(left);
		left = target - sim_time(sim);
	}
	return (!is_stopped(sim));
}
