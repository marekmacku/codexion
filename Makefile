NAME	= codexion

CC		= cc
CFLAGS	= -Wall -Wextra -Werror -pthread

HEADER	= src/codexion.h
SRCS	= src/main.c src/parse.c src/init.c src/clock.c src/state.c \
		  src/log.c src/heap.c src/policy.c src/arbiter.c src/coder.c \
		  src/monitor.c
OBJS	= $(SRCS:.c=.o)

all: $(NAME)

$(NAME): $(OBJS)
	$(CC) $(CFLAGS) $(OBJS) -o $(NAME)

%.o: %.c $(HEADER)
	$(CC) $(CFLAGS) -c $< -o $@

clean:
	rm -f $(OBJS)

fclean: clean
	rm -f $(NAME)

re: fclean all

.PHONY: all clean fclean re
