








def select_groups_optimized(index, cur_group, cur_task_set, best_group, best_val, splits):
    # Check if this group covers all tasks.
    if len(cur_task_set) == num_tasks:
        best_tasks = {task: -1e8 for task in cur_task_set}

        # Compute the per-task best scores for each task and average them together.
        for group in cur_group:
            for task in cur_group[group]:
                best_tasks[task] = max(best_tasks[task], cur_group[group][task])
        group_avg = np.mean(list(best_tasks.values()))

        # Compare with the best grouping seen thus far.
        if group_avg > best_val[0]:
            best_val[0] = group_avg
            best_group.clear()
            best_group.update(cur_group)

    # Base case.
    if len(cur_group) == splits:
        return

    # Back to combinatorics
    for i in range(index, len(rtn_tup)):
        selected_group, selected_dict = rtn_tup[i]

        new_group = cur_group.copy()
        new_group[selected_group] = selected_dict

        new_task_set = cur_task_set.union(selected_group.split('|'))

        if len(new_group) <= splits:
            select_groups_optimized(i + 1, new_group, new_task_set, best_group, best_val, splits)























































































































































































