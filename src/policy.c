/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   policy.c                                           :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: login <login@student.42.fr>                +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by login             #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by login            ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

int	request_before(t_request *first, t_request *second)
{
	if (first->key != second->key)
		return (first->key < second->key);
	return (first->ticket < second->ticket);
}

void	enqueue_request(t_sim *sim, t_coder *coder)
{
	t_request	req;

	pthread_mutex_lock(&sim->state_lock);
	coder->deadline = coder->last_start + sim->cfg.burnout;
	pthread_mutex_unlock(&sim->state_lock);
	req.coder = coder;
	req.ticket = sim->next_ticket;
	sim->next_ticket++;
	req.key = req.ticket;
	if (sim->cfg.policy == POLICY_EDF)
		req.key = coder->deadline;
	heap_push(&sim->queue, req);
}
