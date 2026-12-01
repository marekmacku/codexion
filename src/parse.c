/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   parse.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include <string.h>
#include "codexion.h"

static int	parse_number(char *str, long *out)
{
	long	value;
	int		i;

	if (!str[0])
		return (0);
	value = 0;
	i = 0;
	while (str[i] >= '0' && str[i] <= '9')
	{
		value = value * 10 + (str[i] - '0');
		if (value > MAX_ARG_VALUE)
			return (0);
		i++;
	}
	if (str[i] != '\0')
		return (0);
	*out = value;
	return (1);
}

static int	parse_scheduler(char *str, int *policy)
{
	if (strcmp(str, "fifo") == 0)
		*policy = POLICY_FIFO;
	else if (strcmp(str, "edf") == 0)
		*policy = POLICY_EDF;
	else
		return (0);
	return (1);
}

int	parse_args(int argc, char **argv, t_config *cfg)
{
	long	values[7];
	int		i;

	if (argc != 9)
		return (0);
	i = 0;
	while (i < 7)
	{
		if (!parse_number(argv[i + 1], &values[i]))
			return (0);
		i++;
	}
	if (values[0] < 1 || !parse_scheduler(argv[8], &cfg->policy))
		return (0);
	cfg->coders = values[0];
	cfg->burnout = values[1] * 1000;
	cfg->compile = values[2] * 1000;
	cfg->debug = values[3] * 1000;
	cfg->refactor = values[4] * 1000;
	cfg->required = values[5];
	cfg->cooldown = values[6] * 1000;
	return (1);
}
