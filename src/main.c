/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   main.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <stdio.h>
#include <string.h>
#include "codexion.h"

static int	print_error(char *msg)
{
	fprintf(stderr, "Error: %s\n", msg);
	return (1);
}

static void	join_coders(t_sim *sim, int count)
{
	int	i;

	i = 0;
	while (i < count)
	{
		pthread_join(sim->coders[i].thread, NULL);
		i++;
	}
}

static int	run_simulation(t_sim *sim)
{
	int	created;

	sim->start_us = now_us();
	if (pthread_create(&sim->monitor, NULL, monitor_routine, sim) != 0)
		return (print_error("thread creation failed"));
	created = 0;
	while (created < sim->cfg.coders
		&& pthread_create(&sim->coders[created].thread, NULL,
			coder_routine, &sim->coders[created]) == 0)
		created++;
	if (created < sim->cfg.coders)
		stop_and_wake(sim);
	join_coders(sim, created);
	pthread_join(sim->monitor, NULL);
	if (created < sim->cfg.coders)
		return (print_error("thread creation failed"));
	return (0);
}

int	main(int argc, char **argv)
{
	t_sim	sim;
	int		status;

	memset(&sim, 0, sizeof(sim));
	if (!parse_args(argc, argv, &sim.cfg))
		return (print_error("invalid arguments"));
	if (sim.cfg.required == 0)
		return (0);
	status = 1;
	if (init_sim(&sim))
		status = run_simulation(&sim);
	else
		print_error("initialization failed");
	destroy_sim(&sim);
	return (status);
}
