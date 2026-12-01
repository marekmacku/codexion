/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   codexion.h                                         :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: mmacku <mmacku@student.42.fr>              +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/20 20:06:16 by mmacku            #+#    #+#             */
/*   Updated: 2026/11/20 20:06:16 by mmacku           ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#ifndef CODEXION_H
# define CODEXION_H

# include <pthread.h>

# define MSG_TAKEN "has taken a dongle"
# define MSG_COMPILE "is compiling"
# define MSG_DEBUG "is debugging"
# define MSG_REFACTOR "is refactoring"
# define MSG_BURNED "burned out"
# define MAX_ARG_VALUE 2147483647
# define POLICY_FIFO 0
# define POLICY_EDF 1
# define TICK_US 500
# define SLICE_US 1000
# define URGENT_MARGIN_US 10000

typedef struct s_config
{
	int		coders;
	long	burnout;
	long	compile;
	long	debug;
	long	refactor;
	long	required;
	long	cooldown;
	int		policy;
}	t_config;

typedef struct s_dongle
{
	pthread_mutex_t	lock;
	int				held;
	long			free_at;
}	t_dongle;

typedef struct s_coder
{
	int				id;
	int				first;
	int				second;
	int				granted;
	long			last_start;
	long			compiles;
	long			deadline;
	pthread_t		thread;
	pthread_cond_t	cond;
	struct s_sim	*sim;
}	t_coder;

typedef struct s_request
{
	t_coder	*coder;
	long	key;
	long	ticket;
}	t_request;

typedef struct s_heap
{
	t_request	*items;
	int			size;
}	t_heap;

typedef struct s_sim
{
	t_config		cfg;
	long			start_us;
	int				stop;
	int				finished;
	long			next_ticket;
	t_coder			*coders;
	t_dongle		*dongles;
	t_heap			queue;
	t_request		*spare;
	char			*reserved;
	int				globals_ready;
	int				dongles_ready;
	int				conds_ready;
	pthread_mutex_t	print_lock;
	pthread_mutex_t	state_lock;
	pthread_mutex_t	queue_lock;
	pthread_t		monitor;
}	t_sim;

int			parse_args(int argc, char **argv, t_config *cfg);
int			init_sim(t_sim *sim);
void		destroy_sim(t_sim *sim);
long		now_us(void);
long		sim_time(t_sim *sim);
int			sleep_until(t_sim *sim, long target);
int			is_stopped(t_sim *sim);
void		stop_and_wake(t_sim *sim);
void		print_line(long timestamp, int id, char *msg);
long		log_state(t_coder *coder, char *msg);
long		log_compile_start(t_coder *coder);
long		log_compile_end(t_coder *coder);
void		heap_push(t_heap *heap, t_request req);
t_request	heap_pop(t_heap *heap);
int			request_before(t_request *first, t_request *second);
void		enqueue_request(t_sim *sim, t_coder *coder);
void		arbitrate(t_sim *sim);
void		*coder_routine(void *arg);
void		*monitor_routine(void *arg);

#endif
