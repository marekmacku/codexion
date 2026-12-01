/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   heap.c                                             :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "codexion.h"

static void	swap_requests(t_request *left, t_request *right)
{
	t_request	tmp;

	tmp = *left;
	*left = *right;
	*right = tmp;
}

static void	sift_up(t_heap *heap, int i)
{
	int	parent;

	while (i > 0)
	{
		parent = (i - 1) / 2;
		if (!request_before(&heap->items[i], &heap->items[parent]))
			return ;
		swap_requests(&heap->items[i], &heap->items[parent]);
		i = parent;
	}
}

static void	sift_down(t_heap *heap, int i)
{
	int	best;
	int	child;

	best = i;
	while (1)
	{
		child = 2 * i + 1;
		if (child < heap->size
			&& request_before(&heap->items[child], &heap->items[best]))
			best = child;
		child++;
		if (child < heap->size
			&& request_before(&heap->items[child], &heap->items[best]))
			best = child;
		if (best == i)
			return ;
		swap_requests(&heap->items[i], &heap->items[best]);
		i = best;
	}
}

void	heap_push(t_heap *heap, t_request req)
{
	heap->items[heap->size] = req;
	heap->size++;
	sift_up(heap, heap->size - 1);
}

t_request	heap_pop(t_heap *heap)
{
	t_request	top;

	top = heap->items[0];
	heap->size--;
	heap->items[0] = heap->items[heap->size];
	sift_down(heap, 0);
	return (top);
}
